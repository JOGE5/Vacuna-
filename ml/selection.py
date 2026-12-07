"""Select among existing forecasts using mature, paired validation windows."""
import argparse
import csv
import hashlib
import json
from dataclasses import asdict, dataclass
from datetime import date, timedelta
from math import isfinite
from pathlib import Path
from statistics import fmean


@dataclass(frozen=True)
class SelectionPolicy:
    version: str
    baseline: str
    candidate_order: tuple[str, ...]
    window_count: int
    minimum_pairs: int
    minimum_coverage: float
    minimum_improvement: float
    required_winning_windows: int
    maximum_window_loss: float

    def __post_init__(self):
        object.__setattr__(self, "candidate_order", tuple(self.candidate_order))
        models = (self.baseline, *self.candidate_order)
        if not self.version or not all(models) or len(set(models)) != len(models):
            raise ValueError("Política o identificadores de candidato inválidos")
        if not 1 <= self.required_winning_windows <= self.window_count or self.minimum_pairs < 1:
            raise ValueError("Cantidad de ventanas o pares inválida")
        fractions = (self.minimum_coverage, self.minimum_improvement, self.maximum_window_loss)
        if not all(isfinite(v) and 0 <= v <= 1 for v in fractions) or self.minimum_coverage == 0:
            raise ValueError("Umbral inválido")

    @property
    def sha256(self):
        canonical = json.dumps(asdict(self), sort_keys=True, separators=(",", ":"))
        return hashlib.sha256(canonical.encode()).hexdigest()


@dataclass(frozen=True)
class Pair:
    target: date
    actual: float
    predictions: dict[str, float | None]

    def __post_init__(self):
        values = (self.actual, *(value for value in self.predictions.values() if value is not None))
        if not all(isfinite(value) and value >= 0 for value in values):
            raise ValueError("Observación o pronóstico inválido")


@dataclass(frozen=True)
class SelectionWindow:
    start: date
    end: date
    available_on: date
    pairs: tuple[Pair, ...]

    def __post_init__(self):
        if not self.start <= self.end <= self.available_on:
            raise ValueError("Ventana o fecha de madurez inválida")
        days = [pair.target for pair in self.pairs]
        if len(days) != len(set(days)) or any(not self.start <= day <= self.end for day in days):
            raise ValueError("Objetivos repetidos o fuera de su ventana")


def _available(pairs, models):
    return [pair for pair in pairs if all(pair.predictions.get(model) is not None for model in models)]


def _coverage(common, window, policy):
    return (
        len(common) >= policy.minimum_pairs
        and len(common) >= len(window.pairs) * policy.minimum_coverage
    )


def _mae(pairs, model):
    return fmean(abs(pair.predictions[model] - pair.actual) for pair in pairs)


def decide(policy, windows, as_of, degraded=()):
    """Ignore not-yet-mature windows; a recommendation grants no publication rights."""
    mature = sorted((w for w in windows if w.available_on <= as_of), key=lambda w: w.start)
    if any(right.start <= left.end for left, right in zip(mature, mature[1:])):
        raise ValueError("Ventanas maduras superpuestas")
    recent = mature[-policy.window_count:]
    result = {
        "policy_version": policy.version, "policy_sha256": policy.sha256, "as_of": str(as_of),
        "status": "insufficient_evidence", "selected": None, "fallback": None,
        "windows": [str(window.start) for window in recent], "candidates": {},
    }
    base = policy.baseline
    if len(recent) < policy.window_count or base in degraded:
        result["reason"] = "baseline_degraded" if base in degraded else "immature_windows"
        return result
    if not all(_coverage(_available(w.pairs, [base]), w, policy) for w in recent):
        result["reason"] = "baseline_coverage"
        return result

    eligible = []
    for model in policy.candidate_order:
        if model in degraded:
            result["candidates"][model] = {"status": "degraded"}
        elif all(_coverage(_available(w.pairs, [base, model]), w, policy) for w in recent):
            eligible.append(model)
        else:
            result["candidates"][model] = {"status": "insufficient_pairs"}

    cohort = [_available(w.pairs, [base, *eligible]) for w in recent]
    result.update(status="keep_baseline", selected=base, fallback=base)
    if not all(_coverage(common, w, policy) for common, w in zip(cohort, recent)):
        result["reason"] = "insufficient_shared_cohort"
        return result

    baseline_losses = [_mae(pairs, base) for pairs in cohort]
    reference = fmean(baseline_losses)
    result["baseline_mae"] = reference
    result["common_per_window"] = [len(pairs) for pairs in cohort]
    if reference == 0:
        result["reason"] = "zero_baseline_error"
        return result

    accepted = {}
    for model in eligible:
        losses = [_mae(pairs, model) for pairs in cohort]
        mean_loss = fmean(losses)
        improvement = (reference - mean_loss) / reference
        wins = sum(loss < baseline for loss, baseline in zip(losses, baseline_losses))
        limited = all(
            loss <= baseline * (1 + policy.maximum_window_loss)
            for loss, baseline in zip(losses, baseline_losses)
        )
        qualifies = improvement >= policy.minimum_improvement and wins >= policy.required_winning_windows and limited
        result["candidates"][model] = {
            "mae": mean_loss, "relative_improvement": improvement, "winning_windows": wins,
            "status": "eligible" if qualifies else "stability_or_gain",
        }
        if qualifies:
            accepted[model] = mean_loss
    if accepted:
        result.update(status="recommend_for_review", selected=min(accepted, key=accepted.get))
    return result


def approved_choice(decision, forecasts, registry, now):
    """Pick selected or baseline only with scoped, live approvals from the registry."""
    for version in dict.fromkeys((decision["selected"], decision["fallback"])):
        forecast = forecasts.get(version) if version is not None else None
        if forecast is None or forecast.model_version != version or forecast.valid_until <= now:
            continue
        approval = registry.find_approval(forecast)
        if approval is not None and approval.permits(forecast, now):
            return forecast
    return None


def historical_windows(path, policy, lag):
    """Read only previously emitted selection rows. Calibration and test columns stay idle."""
    models = (policy.baseline, *policy.candidate_order)
    folds = {}
    with path.open(newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            phase = row["phase"]
            if phase not in {"selection_1", "selection_2", "selection_3"}:
                continue
            target = date.fromisoformat(row["target"])
            pair = Pair(target, float(row["actual"]), {m: float(row[m]) if row[m] else None for m in models})
            folds.setdefault(phase, []).append(pair)
    return [
        SelectionWindow(pairs[0].target, pairs[-1].target, pairs[-1].target + timedelta(days=lag), tuple(pairs))
        for pairs in folds.values()
    ]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("predictions", type=Path)
    parser.add_argument("--policy", type=Path, required=True)
    parser.add_argument("--as-of", type=date.fromisoformat, required=True)
    parser.add_argument("--lag", type=int, required=True, help="Assumed reporting delay in days")
    args = parser.parse_args()
    if args.lag < 0:
        parser.error("El retraso debe ser no negativo")
    policy = SelectionPolicy(**json.loads(args.policy.read_text()))
    windows = historical_windows(args.predictions, policy, args.lag)
    print(json.dumps({"kind": "retrospective", **decide(policy, windows, args.as_of)}, indent=2))
