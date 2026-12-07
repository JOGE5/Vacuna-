"""Generate a fictional, versioned daily aggregate for the VacunaPlus pilot."""
import argparse
import csv
from dataclasses import dataclass
from datetime import date, datetime, time, timedelta
from pathlib import Path
from random import Random
from zoneinfo import ZoneInfo

SOURCE = "vacunaplus-synthetic-v1"
SEED = 20261207
START = date(2025, 12, 1)
END = date(2026, 11, 30)
BOLIVIA = ZoneInfo("America/La_Paz")

FIELDS = (
    "local_date", "site_id", "vaccine_id", "source", "version",
    "available_at", "quality_status", "is_open", "campaign_active", "applied_doses",
    "requested_doses", "unique_requests", "confirmed_appointments",
    "arrivals_with_appointment", "arrivals_without_appointment", "attended_people",
    "not_vaccinated_people", "capacity_doses", "usable_stock_doses", "committed_doses",
)


@dataclass(frozen=True)
class Profile:
    site_id: str
    vaccine_id: str
    daily_demand: int
    daily_capacity: int
    weekly_stock_target: int
    opens_saturday: bool


PROFILES = (
    Profile("sim-sede-norte", "sim-bcg", 31, 35, 170, True),
    Profile("sim-sede-norte", "sim-pentavalente", 43, 46, 210, True),
    Profile("sim-sede-sur", "sim-bcg", 22, 26, 95, False),
    Profile("sim-sede-sur", "sim-pentavalente", 34, 37, 125, False),
)
WEEKDAY_FACTOR = (1.18, 1.05, 0.93, 1.03, 0.90, 0.52, 0.0)
CLOSURES = {date(2025, 12, 29), date(2026, 4, 13), date(2026, 10, 26)}


def activity(profile, rng, day, opening_stock, opened, campaign):
    capacity = max(1, profile.daily_capacity + rng.randint(-4, 4)) if opened else 0
    campaign_factor = 1.55 if campaign else 1.0
    level_factor = 0.87 if day >= date(2026, 8, 1) else 1.0
    expected = profile.daily_demand * WEEKDAY_FACTOR[day.weekday()] * campaign_factor * level_factor
    requests = max(0, round(rng.gauss(expected, 4))) if opened else 0
    confirmed = min(capacity, round(requests * rng.uniform(0.62, 0.88)))
    booked_arrivals = round(confirmed * rng.uniform(0.78, 1.0))
    walk_ins = round((requests - confirmed) * rng.uniform(0.35, 0.82))
    attended = min(capacity, booked_arrivals + walk_ins)
    applied = min(opening_stock, attended)
    return {
        "applied_doses": applied,
        "requested_doses": requests,
        "unique_requests": requests,
        "confirmed_appointments": confirmed,
        "arrivals_with_appointment": booked_arrivals,
        "arrivals_without_appointment": walk_ins,
        "attended_people": attended,
        "not_vaccinated_people": attended - applied,
        "capacity_doses": capacity,
        "usable_stock_doses": opening_stock,
        "committed_doses": min(opening_stock, confirmed),
    }


def report_versions(rng, day, context, counts):
    available = datetime.combine(day, time(20), BOLIVIA)
    if rng.random() < 0.025:
        yield {**context, "version": 1, "quality_status": "missing", "available_at": available.isoformat()}
        return
    if counts["applied_doses"] and rng.random() < 0.13:
        yield {
            **context, "version": 1, "quality_status": "partial", "available_at": available.isoformat(),
            "applied_doses": max(0, counts["applied_doses"] - rng.randint(1, 4)),
        }
        version, quality, lag = 2, "revised", rng.randint(1, 5)
    else:
        version, quality, lag = 1, "complete", rng.choices((0, 1, 2), weights=(10, 3, 1))[0]
    yield {
        **context, **counts, "version": version, "quality_status": quality,
        "available_at": (available + timedelta(days=lag)).isoformat(),
    }


def generate(seed=SEED):
    for profile in PROFILES:
        rng = Random(f"{seed}:{profile.site_id}:{profile.vaccine_id}")
        stock = profile.weekly_stock_target
        for offset in range((END - START).days + 1):
            day = START + timedelta(days=offset)
            weekday = day.weekday()
            opened = day not in CLOSURES and (weekday < 5 or (weekday == 5 and profile.opens_saturday))
            campaign = (
                date(2026, 3, 9) <= day <= date(2026, 3, 21)
                or date(2026, 9, 14) <= day <= date(2026, 9, 26)
            )
            supply_interrupted = (
                profile.site_id == "sim-sede-sur" and date(2026, 7, 6) <= day <= date(2026, 7, 19)
            )
            if opened and not supply_interrupted and (weekday == 0 or day - timedelta(days=1) in CLOSURES):
                stock = max(stock, profile.weekly_stock_target)
            counts = activity(profile, rng, day, stock, opened, campaign)
            stock -= counts["applied_doses"]
            context = {
                "local_date": day.isoformat(), "site_id": profile.site_id, "vaccine_id": profile.vaccine_id,
                "source": SOURCE, "is_open": str(opened).lower(), "campaign_active": str(campaign).lower(),
            }
            yield from report_versions(rng, day, context, counts)


def write_csv(path, seed=SEED):
    with path.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=FIELDS, lineterminator="\n")
        writer.writeheader()
        writer.writerows(generate(seed))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--seed", type=int, default=SEED)
    args = parser.parse_args()
    write_csv(args.out, args.seed)
