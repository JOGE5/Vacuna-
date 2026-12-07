"""Exploratory level-shift benchmark, separate from the first evaluation."""
import argparse
import json
import warnings
from math import ceil, log
from pathlib import Path
from time import perf_counter

import numpy as np
import pandas as pd
from sklearn.ensemble import RandomForestRegressor
from statsmodels.tsa.exponential_smoothing.ets import ETSModel
from threadpoolctl import threadpool_limits

from .benchmark import DESIGNS, features, metrics, reference_predictions
from .data import load_series

MODELS = (
    "seasonal_naive", "seasonal_profile", "rf_original", "rf_normalized",
    "rf_recent_window", "rf_recent_weight", "rf_seasonal_residual",
    "ets_additive", "holt_winters_damped",
)
NOMINAL = 0.8


def windows(test, horizon, frequency, last, delay=0):
    selection_size, calibration_size = (35, 35) if frequency == "D" else (8, 12)
    calibration_end = test - horizon - delay + 1
    calibration_start = calibration_end - calibration_size
    selection_end = calibration_start - horizon - delay + 1
    edges = [selection_end - i * selection_size for i in (3, 2, 1, 0)]
    return [
        *[(f"selection_{i}", left, right)
          for i, (left, right) in enumerate(zip(edges, edges[1:]), 1)],
        ("calibration", calibration_start, calibration_end),
        ("holdout", test, last + 1),
    ]


def make_forest():
    return RandomForestRegressor(
        n_estimators=160, max_depth=8, min_samples_leaf=4, random_state=42, n_jobs=1,
    )


def fit_forest(name, history, frame, refs, targets, design, frequency):
    train = history
    recent_window, half_life = (84, 42) if frequency == "D" else (48, 18)
    window = frame[f"mean_{design.season}"].clip(lower=1)
    seasonal = refs.recent_season_profile.fillna(window)
    scale = window
    offset = seasonal.fillna(0)
    weights = None
    if name == "rf_recent_window":
        train = train.loc[train.index >= train.index[-1] - recent_window + 1]
    if name == "rf_recent_weight":
        age = train.index[-1].ordinal - train.index.asi8
        weights = np.exp(-log(2) * age / half_life)
    if name in {"rf_normalized", "rf_seasonal_residual"}:
        # The initial warm-up does not supply a scale. Never divide those labels by one.
        train = train.loc[scale.loc[train.index].notna()]
    if name == "rf_normalized":
        target = train / scale.loc[train.index]
    elif name == "rf_seasonal_residual":
        target = (train - offset.loc[train.index]) / scale.loc[train.index]
    else:
        target = train

    before = perf_counter()
    model = make_forest().fit(frame.loc[train.index], target, sample_weight=weights)
    after_fit = perf_counter()
    predicted = model.predict(frame.loc[targets])
    after_prediction = perf_counter()
    if name in {"rf_normalized", "rf_seasonal_residual"}:
        predicted = predicted * scale.loc[targets].to_numpy()
    if name == "rf_seasonal_residual":
        predicted = predicted + offset.loc[targets].to_numpy()
    return np.maximum(0, predicted), (after_fit - before, after_prediction - after_fit), 0


def fit_ets(name, series, cutoff, targets, horizon, season, delay):
    history = series.loc[:cutoff]
    scale = max(1.0, float(history.median()))
    damped = name == "holt_winters_damped"
    options = dict(trend="add" if damped else None, damped_trend=damped,
                   seasonal="add", seasonal_periods=season)
    # ETS requires a regular observed array. Carry only past values internally;
    # the original missing observations remain missing for scoring and lags.
    regular = (series / scale).ffill()
    before = perf_counter()
    with warnings.catch_warnings(record=True) as fit_warnings:
        warnings.simplefilter("always")
        trained = ETSModel(regular.loc[:cutoff], **options).fit(disp=False, maxiter=180)
    after_fit = perf_counter()
    predicted = []
    for target in targets:
        origin = target - horizon - delay
        replay = ETSModel(
            regular.loc[:origin], initialization_method="known",
            initial_level=trained.initial_level,
            initial_trend=trained.initial_trend if damped else None,
            initial_seasonal=trained.initial_seasonal, **options,
        )
        state = replay.smooth(trained.params.iloc[:len(replay.param_names)].to_numpy())
        predicted.append(max(0.0, float(state.forecast(horizon + delay).iloc[-1] * scale)))
    return predicted, (after_fit - before, perf_counter() - after_fit), len(fit_warnings)


def calibration_radius(error, nominal=NOMINAL):
    ordered = np.sort(np.abs(error))
    rank = ceil((len(ordered) + 1) * nominal)
    return float(ordered[rank - 1]) if rank <= len(ordered) else None


def change_alerts(errors, scale):
    upward, downward = 0.0, 0.0
    for when, error in errors.items():
        normalized = error / scale
        upward = max(0.0, upward + normalized - 0.5)
        downward = max(0.0, downward - normalized - 0.5)
        if max(upward, downward) >= 5.0:
            yield {"target": str(when), "signal": "overforecast" if upward >= 5.0 else "underforecast"}
            upward, downward = 0.0, 0.0


def interval_and_reserve(calibration, holdout, model, planning_limit=None):
    calibrated_errors = calibration[model] - calibration.actual
    radius = calibration_radius(calibrated_errors)
    errors = holdout[model] - holdout.actual
    scale = max(1.0, float(np.median(np.abs(calibrated_errors))))
    result = {
        "nominal": NOMINAL, "calibration_n": len(calibration), "radius": radius,
        "change_alerts": list(change_alerts(errors, scale)), "change_scale": scale,
    }
    if radius is None:
        return result
    point = holdout[model]
    low, high = (point - radius).clip(lower=0), point + radius
    actual = holdout.actual
    # Interval score penalizes width and any miss at 2 / alpha.
    below, above = (low - actual).clip(lower=0), (actual - high).clip(lower=0)
    result.update({
        "test_n": len(actual),
        "coverage": float(((actual >= low) & (actual <= high)).mean()),
        "mean_width": float((high - low).mean()),
        "interval_score": float((high - low + (2 / (1 - NOMINAL)) * (below + above)).mean()),
    })
    scenarios = {}
    for name, reserve in (("point", point), ("upper", high)):
        allocated = np.ceil(reserve)
        capacity = allocated if planning_limit is None else allocated.clip(upper=planning_limit)
        served = np.minimum(capacity, actual)
        scenarios[name] = {
            "planned_doses": int(allocated.sum()),
            "unmet_doses": int((actual - served).clip(lower=0).sum()),
            "unspent_doses": int((allocated - served).sum()),
        }
    result["hypothetical_reserve"] = {
        "limit_doses_per_period": planning_limit, **scenarios,
    }
    return result


def evaluate(series, test, horizon, frequency, delay=0, planning_limit=None):
    design = DESIGNS[frequency]
    frame, _ = features(series, horizon, delay, design.season)
    refs = reference_predictions(series, frame, horizon, delay, design.season)
    results, outputs, timings = {}, {}, {}
    validation_mae = {}
    choice = None
    for phase, start, end in windows(test, horizon, frequency, series.index[-1], delay):
        cutoff = start - horizon - delay
        history = series.loc[:cutoff].dropna()
        observed = series.loc[(series.index >= start) & (series.index < end)].dropna()
        common = observed.index[refs.seasonal_naive.reindex(observed.index).notna()]
        if len(history) < design.minimum_train or common.empty:
            raise ValueError(f"Ventana sin cobertura suficiente en {phase} a horizonte {horizon}")
        predictions = pd.DataFrame({
            "actual": observed.reindex(common),
            "seasonal_naive": refs.seasonal_naive.reindex(common),
            "seasonal_profile": refs.recent_season_profile.reindex(common),
        })
        per_model, warnings_by_model = {}, {}
        for name in MODELS[2:]:
            if name.startswith("rf_"):
                forecast, times, warning_count = fit_forest(name, history, frame, refs, common, design, frequency)
            else:
                forecast, times, warning_count = fit_ets(
                    name, series, cutoff, common, horizon, design.season, delay,
                )
            predictions[name] = forecast
            per_model[name] = {"fit_ms": times[0] * 1000, "prediction_batch_ms": times[1] * 1000,
                               "predictions": len(common)}
            if warning_count:
                warnings_by_model[name] = warning_count
        scores = {name: metrics(predictions.actual, predictions[name], len(observed)) for name in MODELS}
        results[phase] = {
            "start": str(start), "end": str(end - 1), "fit_cutoff": str(cutoff),
            "observed": len(observed), "comparable": len(common), "fit_n": len(history),
            "fit_warnings": warnings_by_model, "scores": scores,
        }
        if phase == "selection_3":
            validation_mae = {
                name: float(np.mean([window["scores"][name]["mae"] for window in results.values()]))
                for name in MODELS
            }
            choice = min(MODELS, key=validation_mae.get)
        timings[phase] = per_model
        outputs[phase] = predictions
    result = {
        "chosen_from_selection": choice, "selection_mae": validation_mae, "windows": results,
        "interval_and_stock_stress": interval_and_reserve(
            outputs["calibration"], outputs["holdout"], choice, planning_limit,
        ),
    }
    return result, pd.concat(outputs, names=["phase", "target"]), timings


def run(path, test_start, frequency, kind, output, delay=0, planning_limit=None):
    series, audit = load_series(path, frequency)
    test = pd.Period(test_start, freq=frequency)
    report = {"protocol_revision": "phase2-corrected", "kind": kind, "scope": path.stem, "unit": "doses", "period": frequency,
              "delay_assumption": delay, "dataset": audit, "test_start": str(test), "horizons": {}}
    timing = {}
    output.mkdir(parents=True, exist_ok=True)
    with threadpool_limits(limits=1):
        for horizon in DESIGNS[frequency].horizons:
            result, rows, duration = evaluate(series, test, horizon, frequency, delay, planning_limit)
            timing[str(horizon)] = duration
            report["horizons"][str(horizon)] = result
            rows.to_csv(output / f"h{horizon}.csv", float_format="%.6f")
    (output / "metrics.json").write_text(json.dumps(report, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    (output / "timing.json").write_text(json.dumps(timing, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    parser.add_argument("--test-start", required=True)
    parser.add_argument("--frequency", choices=DESIGNS, default="D")
    parser.add_argument("--kind", choices=("retrospective", "new_holdout", "synthetic"), required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--delay", type=int, default=0)
    parser.add_argument("--planning-limit", type=int)
    args = parser.parse_args()
    if args.delay < 0 or (args.planning_limit is not None and args.planning_limit < 0):
        parser.error("El retraso y el límite deben ser no negativos")
    run(args.csv, args.test_start, args.frequency, args.kind, args.out, args.delay, args.planning_limit)
