"""Run a reproducible, expanding-window benchmark with direct forecasts."""
import argparse
import json
import platform
from dataclasses import dataclass
from math import ceil
from pathlib import Path

import numpy as np
import pandas as pd
import sklearn
from sklearn.ensemble import HistGradientBoostingRegressor, RandomForestRegressor
from sklearn.impute import SimpleImputer
from sklearn.inspection import permutation_importance
from sklearn.pipeline import make_pipeline
from threadpoolctl import threadpool_limits

from .data import load_series
from .plots import write_plot

SEED = 42
RF_MODELS = ("rf_calendar", "rf_lags_d6", "rf_lags_d12")
BASELINES = ("seasonal_naive", "last_observed", "moving_mean")
MODELS = BASELINES + ("same_season_median", "recent_season_profile") + RF_MODELS + (
    "hist_gradient_mae",
)


@dataclass(frozen=True)
class Design:
    season: int
    validation_periods: int
    minimum_train: int
    horizons: tuple[int, ...]


DESIGNS = {
    "D": Design(7, 42, 60, (1, 7, 14)),
    "M": Design(12, 12, 30, (1, 3)),
}


def features(series, horizon, delay, season):
    """Index rows by target. Observation-derived inputs end at target - h - delay."""
    first_lag = horizon + delay
    seasonal_lag = ceil(first_lag / season) * season
    available = series.shift(first_lag)
    frame = pd.DataFrame(index=series.index)
    if series.index.freqstr == "D":
        frame["weekday"] = series.index.dayofweek
        frame["day_of_month"] = series.index.day
    frame["month"] = series.index.month
    frame["time_index"] = np.arange(len(series))
    calendar = tuple(frame.columns)
    for offset in (0, 1, 2, season - 1, 2 * season - 1):
        frame[f"observed_offset_{offset}"] = available.shift(offset)
    for step in range(4):
        frame[f"same_season_{step + 1}"] = series.shift(seasonal_lag + step * season)
    for window in (season, 4 * season):
        rolling = available.rolling(window, min_periods=1)
        frame[f"mean_{window}"] = rolling.mean()
        frame[f"n_{window}"] = rolling.count()
    return frame, calendar


def reference_predictions(series, frame, horizon, delay, season):
    available = series.shift(horizon + delay)
    # This fallback is explicitly last *observed*, even if the latest day is missing.
    last = available.ffill()
    season_history = frame[[f"same_season_{i}" for i in range(1, 5)]]
    moving = frame[f"mean_{season}"]
    # Local seasonal profile with recency, scaled only by observed prior values.
    historic_level = frame[f"mean_{4 * season}"]
    ratio = moving.div(historic_level.where(historic_level > 0)).clip(0.25, 4)
    median = season_history.median(axis=1)
    if season == 7:
        # Match the target weekday over the last four weeks, re-scaling by its
        # own week's level to track large campaign shifts.
        first_season = ceil((horizon + delay) / season) * season
        past_levels = pd.concat([
            series.rolling(season, min_periods=3).mean().shift(first_season + i * season)
            for i in range(4)
        ], axis=1)
        past_levels.columns = season_history.columns
        weekday_ratio = season_history.div(past_levels.where(past_levels > 0)).median(axis=1)
        profiled = (weekday_ratio * moving).fillna(median)
    else:
        profiled = (median * ratio).fillna(median)
    return pd.DataFrame({
        "seasonal_naive": frame["same_season_1"],
        "last_observed": last,
        "moving_mean": moving.fillna(last),
        "same_season_median": median,
        "recent_season_profile": profiled,
    })


def estimator(name):
    if name == "hist_gradient_mae":
        return HistGradientBoostingRegressor(
            loss="absolute_error", max_iter=120, max_leaf_nodes=8,
            min_samples_leaf=10, l2_regularization=2, early_stopping=False,
            random_state=SEED,
        )
    depth = 12 if name == "rf_lags_d12" else 6
    return make_pipeline(
        SimpleImputer(strategy="median", add_indicator=True, keep_empty_features=True),
        RandomForestRegressor(
            n_estimators=200, max_depth=depth, min_samples_leaf=3,
            random_state=SEED, n_jobs=1,
        ),
    )


def metrics(actual, predicted, observed):
    error = predicted.to_numpy() - actual.to_numpy()
    denominator = actual.sum()
    return {
        "n": len(actual),
        "coverage_of_observed": len(actual) / observed,
        "mae": float(np.abs(error).mean()),
        "rmse": float(np.sqrt(np.square(error).mean())),
        "bias": float(error.mean()),
        "wape": float(np.abs(error).sum() / denominator) if denominator else None,
    }


def evaluate(series, test_start, design, horizon, delay=0, *, explain=True):
    frame, calendar = features(series, horizon, delay, design.season)
    references = reference_predictions(series, frame, horizon, delay, design.season)
    # End validation at the last label available to the first test origin.
    validation_end = test_start - horizon - delay + 1
    boundaries = [validation_end - i * design.validation_periods for i in (3, 2, 1, 0)]
    windows = [(f"validation_{i}", start, end) for i, (start, end) in enumerate(
        zip(boundaries, boundaries[1:]), start=1
    )]
    windows.append(("test", test_start, series.index[-1] + 1))
    scores, predictions, importance, folds = {}, [], [], {}
    selection = None
    for phase, start, end in windows:
        fit_cutoff = start - horizon - delay
        training = series.loc[:fit_cutoff].dropna()
        observed = series.loc[(series.index >= start) & (series.index < end)].dropna()
        refs = references.loc[observed.index]
        eligible = refs.dropna().index
        if len(training) < design.minimum_train or len(eligible) == 0:
            raise ValueError(f"Datos insuficientes en {phase}, horizonte {horizon}")
        actual = observed.loc[eligible]
        preds = refs.loc[eligible].copy()
        for name in (*RF_MODELS, "hist_gradient_mae"):
            columns = list(calendar) if name == "rf_calendar" else list(frame.columns)
            model = estimator(name)
            model.fit(frame.loc[training.index, columns], training)
            test_features = frame.loc[eligible, columns]
            preds[name] = np.maximum(0, model.predict(test_features))
            if explain and phase != "test" and name in RF_MODELS[1:]:
                result = permutation_importance(
                    model, test_features, actual, scoring="neg_mean_absolute_error",
                    n_repeats=5, random_state=SEED, n_jobs=1,
                )
                importance.extend({
                    "phase": phase, "model": name, "feature": feature,
                    "mae_increase": float(mean), "repeat_sd": float(std),
                } for feature, mean, std in zip(
                    columns, result.importances_mean, result.importances_std
                ))
        scores[phase] = {name: metrics(actual, preds[name], len(observed)) for name in MODELS}
        for score in scores[phase].values():
            base = scores[phase]["seasonal_naive"]["mae"]
            score["improvement_vs_seasonal"] = (base - score["mae"]) / base if base else None
        folds[phase] = {
            "target_start": str(start), "target_end": str(end - 1),
            "train_cutoff": str(fit_cutoff), "train_observed": len(training),
            "observed": len(observed), "common_n": len(eligible),
            "calendar_periods": end.ordinal - start.ordinal,
            "reference_coverage": refs.notna().sum().to_dict(),
        }
        # Keep absent targets and unavailable baselines visible in the CSV.
        rows = series.loc[(series.index >= start) & (series.index < end)].to_frame()
        rows = rows.join(refs).join(preds.drop(columns=refs.columns))
        rows["common_sample"] = rows.index.isin(eligible)
        rows["origin"] = rows.index - horizon
        rows["feature_cutoff"] = rows.index - horizon - delay
        rows["phase"] = phase
        predictions.append(rows)
        if phase == "validation_3":
            validation_mae = {
                name: float(np.mean([score[name]["mae"] for score in scores.values()]))
                for name in MODELS
            }
            selection = min(MODELS, key=validation_mae.get)
    return {
        "validation_mean_mae": validation_mae, "selected_before_test": selection,
        "best_rf_before_test": min(RF_MODELS, key=validation_mae.get),
        "folds": folds, "scores": scores, "permutation_validation": importance,
    }, pd.concat(predictions).rename_axis("target")


def run(path, output, frequency, test_start, delays):
    series, audit = load_series(path, frequency)
    design = DESIGNS[frequency]
    cutoff = pd.Period(test_start, freq=frequency)
    if not series.index[0] < cutoff <= series.index[-1]:
        raise ValueError("El corte de test debe estar dentro de la serie")
    report = {
        "audit": audit, "series_id": path.stem, "frequency": frequency, "unit": "doses",
        "horizon_unit": "days" if frequency == "D" else "months",
        "seasonal_periods": design.season, "validation_periods": design.validation_periods,
        "test_start": str(cutoff), "seed": SEED,
        "python": platform.python_version(), "numpy": np.__version__,
        "pandas": pd.__version__, "scikit_learn": sklearn.__version__,
        "experiments": {},
    }
    if frequency == "D":
        legacy = series.to_frame().assign(seasonal_naive=series.shift(7)).loc[cutoff:]
        common = legacy.dropna()
        if not common.empty:
            report["weekly_reference"] = metrics(
                common.actual, common.seasonal_naive, int(legacy.actual.count())
            )
    outputs = {}
    # Fixed threads avoid CPU oversubscription in HistGradientBoosting.
    with threadpool_limits(limits=1):
        for delay in delays:
            for horizon in design.horizons:
                key = f"h{horizon}_delay{delay}"
                result, rows = evaluate(series, cutoff, design, horizon, delay, explain=delay == 0)
                report["experiments"][key] = result
                outputs[key] = (rows, horizon, delay)
    output.mkdir(parents=True, exist_ok=True)
    for key, (rows, horizon, delay) in outputs.items():
        rows.to_csv(output / f"{key}.csv", float_format="%.6f")
        if delay == 0:
            chosen = report["experiments"][key]["selected_before_test"]
            write_plot(rows, chosen, horizon, output / f"{key}.svg")
    (output / "metrics.json").write_text(
        json.dumps(report, indent=2, allow_nan=False) + "\n", encoding="utf-8"
    )
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--frequency", choices=DESIGNS, default="D")
    parser.add_argument("--test-start", default="2022-06-12")
    parser.add_argument("--delay", type=int, nargs="+", default=[0])
    options = parser.parse_args()
    if min(options.delay) < 0:
        parser.error("El retraso debe ser no negativo")
    try:
        report = run(options.csv, options.out, options.frequency, options.test_start, options.delay)
    except ValueError as error:
        parser.exit(2, f"Benchmark no disponible: {error}\n")
    if "weekly_reference" in report:
        print("Referencia semanal:", report["weekly_reference"])
    for key, result in report["experiments"].items():
        chosen = result["selected_before_test"]
        print(key, chosen, result["scores"]["test"][chosen])


if __name__ == "__main__":
    main()
