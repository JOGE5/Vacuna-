"""Audit and replay daily, versioned site/product aggregates as available at origin."""
import argparse
import csv
import hashlib
import json
import re
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, datetime, time, timedelta, timezone
from pathlib import Path

import pandas as pd

from .api import BOLIVIA
from .benchmark import features, metrics, reference_predictions

REQUIRED = {
    "local_date", "site_id", "vaccine_id", "source", "version",
    "available_at", "quality_status", "is_open", "applied_doses",
}
OPTIONAL = {
    "municipality_snis", "requested_doses", "unique_requests",
    "confirmed_appointments", "arrivals_with_appointment", "arrivals_without_appointment",
    "attended_people", "not_vaccinated_people", "capacity_doses", "usable_stock_doses",
    "committed_doses", "confirmed_inbound_doses", "campaign_active",
}
QUALITY = {"partial", "complete", "revised", "missing"}
FINAL = {"complete", "revised"}
HORIZONS = (1, 7, 14)
IDENTIFIER = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}")
INTEGER = re.compile(r"[0-9]+")


@dataclass(frozen=True)
class Observation:
    day: date
    available: datetime
    version: int
    quality: str
    is_open: bool | None
    doses: int | None


def parse_day(value):
    parsed = date.fromisoformat(value)
    if parsed.isoformat() != value:
        raise ValueError("fecha local esperada en formato YYYY-MM-DD")
    return parsed


def parse_timestamp(value):
    parsed = datetime.fromisoformat(value)
    if parsed.utcoffset() is None:
        raise ValueError("marca de disponibilidad sin zona horaria")
    return parsed.astimezone(timezone.utc)


def parse_count(value, field):
    if not value:
        return None
    if not INTEGER.fullmatch(value):
        raise ValueError(f"{field} debe ser un entero no negativo")
    return int(value)


def parse_boolean(value, field):
    mapping = {"true": True, "false": False, "": None}
    if value not in mapping:
        raise ValueError(f"{field} debe ser true, false o vacío")
    return mapping[value]


def parse_row(row):
    series = tuple(row[field] for field in ("site_id", "vaccine_id", "source"))
    if not all(IDENTIFIER.fullmatch(value) for value in series):
        raise ValueError("identificador de sede, producto o fuente inválido")
    day = parse_day(row["local_date"])
    available = parse_timestamp(row["available_at"])
    if available.astimezone(BOLIVIA).date() < day:
        raise ValueError("disponibilidad anterior a la fecha del evento")
    version = parse_count(row["version"], "version")
    quality = row["quality_status"]
    if not version or quality not in QUALITY:
        raise ValueError("versión o estado de calidad inválido")
    doses = parse_count(row["applied_doses"], "applied_doses")
    opened = parse_boolean(row["is_open"], "is_open")
    if quality in FINAL and (doses is None or opened is None):
        raise ValueError("una observación completa requiere dosis y estado de apertura")
    if quality == "missing" and doses is not None:
        raise ValueError("un reporte ausente no puede contener una cantidad")
    if opened is False and doses not in (0, None):
        raise ValueError("un cierre declarado contiene dosis aplicadas")
    if row.get("municipality_snis") and not re.fullmatch(r"[0-9]{6}", row["municipality_snis"]):
        raise ValueError("código municipal SNIS inválido")
    if "campaign_active" in row:
        parse_boolean(row["campaign_active"], "campaign_active")
    for field in (set(row) & OPTIONAL) - {"municipality_snis", "campaign_active"}:
        parse_count(row[field], field)
    return series, Observation(day, available, version, quality, opened, doses)


def load(path):
    groups = defaultdict(lambda: defaultdict(list))
    with path.open(newline="", encoding="utf-8-sig") as stream:
        reader = csv.DictReader(stream)
        fields = reader.fieldnames or []
        if len(set(fields)) != len(fields) or not REQUIRED <= set(fields) <= REQUIRED | OPTIONAL:
            raise ValueError("cabecera fuera del contrato agregado o con campos duplicados")
        for number, row in enumerate(reader, start=2):
            try:
                if None in row or None in row.values():
                    raise ValueError("número de campos distinto al de la cabecera")
                series, observation = parse_row(row)
            except (ValueError, TypeError) as error:
                raise ValueError(f"Fila {number}: {error}") from None
            groups[series][observation.day].append(observation)
    if not groups:
        raise ValueError("archivo sin observaciones")
    for revisions_by_day in groups.values():
        for revisions in revisions_by_day.values():
            revisions.sort(key=lambda item: item.version)
            if any(
                b.version == a.version or b.available <= a.available
                for a, b in zip(revisions, revisions[1:])
            ):
                raise ValueError("se encontró una versión repetida o fuera de orden de disponibilidad")
    return groups


def snapshot(revisions_by_day, cutoff):
    """The current quality can invalidate an older version; never skip a later withdrawal."""
    return {
        day: item
        for day, revisions in revisions_by_day.items()
        for item in [next((r for r in reversed(revisions) if r.available <= cutoff), None)]
        if item is not None
    }


def daily_reference(origin, target, revisions_by_day):
    # End of the origin date in Bolivia. A revision at next midnight is unavailable.
    local_cutoff = datetime.combine(origin + timedelta(days=1), time(), BOLIVIA)
    visible = snapshot(revisions_by_day, local_cutoff - timedelta(microseconds=1))
    observed = {day: item.doses for day, item in visible.items() if day <= origin and item.quality in FINAL}
    if not observed:
        return None
    start = min(min(observed), target - timedelta(days=28))
    index = pd.period_range(start, target, freq="D")
    series = pd.Series(observed, dtype=float)
    series.index = pd.PeriodIndex(series.index, freq="D")
    series = series.reindex(index)
    horizon = (target - origin).days
    frame, _ = features(series, horizon, 0, 7)
    refs = reference_predictions(series, frame, horizon, 0, 7).iloc[-1]
    return refs if refs.notna().all() else None


def replay(revisions_by_day, start, cutoff):
    available = snapshot(revisions_by_day, cutoff)
    actuals = {
        day: item.doses for day, item in available.items()
        if day >= start and item.quality in FINAL
    }
    final_before_test = sum(day < start and item.quality in FINAL for day, item in available.items())
    summary = {
        "calendar_start": str(min(available)) if available else None,
        "calendar_end": str(max(available)) if available else None,
        "days_visible": len(available),
        "days_with_revisions": sum(
            sum(item.available <= cutoff for item in revisions) > 1
            for revisions in revisions_by_day.values()
        ),
        "confirmed_zero_days": sum(item.quality in FINAL and item.doses == 0 for item in available.values()),
        "closed_days": sum(item.quality in FINAL and item.is_open is False for item in available.values()),
        "final_observations_before_test": final_before_test,
        "final_test_observations": len(actuals),
        "horizons": {},
    }
    for horizon in HORIZONS:
        common = {
            day: refs for day in sorted(actuals)
            if (refs := daily_reference(day - timedelta(days=horizon), day, revisions_by_day)) is not None
        }
        result = {"common_n": len(common), "status": "scored" if common else "insufficient_data"}
        if common:
            forecasts = pd.DataFrame.from_dict(common, orient="index")
            labels = pd.Series(actuals).loc[forecasts.index]
            result["scores"] = {
                model: metrics(labels, forecasts[model], len(actuals)) for model in forecasts
            }
        summary["horizons"][str(horizon)] = result
    return summary


def run(path: Path, test_start, cutoff, kind):
    if cutoff.astimezone(BOLIVIA).date() < test_start:
        raise ValueError("el corte de evaluación precede al inicio del test")
    groups = load(path)
    series = [
        {"site_id": site, "vaccine_id": vaccine, "source": source, **replay(revisions, test_start, cutoff)}
        for (site, vaccine, source), revisions in sorted(groups.items())
    ]
    return {
        "input_kind": kind, "scope": "site", "frequency": "daily", "metric": "applied_doses",
        "unit": "doses", "input_sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "test_start": str(test_start), "audit_cutoff": cutoff.isoformat(), "series": series,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    parser.add_argument("--test-start", type=parse_day, required=True)
    parser.add_argument("--audit-cutoff", type=parse_timestamp, required=True)
    parser.add_argument("--kind", choices=["pilot", "synthetic"], required=True)
    args = parser.parse_args()
    try:
        print(json.dumps(run(args.csv, args.test_start, args.audit_cutoff, args.kind),
                         indent=2, allow_nan=False))
    except (OSError, ValueError) as error:
        parser.exit(2, f"Piloto no evaluable: {error}\n")
