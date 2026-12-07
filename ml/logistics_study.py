"""Reproduce a logistics comparison using only the committed synthetic source."""
import argparse
import csv
import hashlib
import json
from collections import defaultdict
from datetime import date, timedelta
from pathlib import Path

from .logistics import Costs, Lot, Study, compare_plans
from .queue_simulation import simulate_queue
from .synthetic_pilot import SOURCE


def make_study(path, reference, costs=None):
    weeks = defaultdict(list)
    with path.open(newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            if row["source"] != SOURCE:
                raise ValueError("El estudio admite únicamente el CSV de demostración")
            day = date.fromisoformat(row["local_date"])
            if (
                row["site_id"] == "sim-sede-sur" and row["vaccine_id"] == "sim-bcg"
                and row["quality_status"] in {"complete", "revised"}
                and row["is_open"] == "true" and day.weekday() < 5
                and date(2026, 9, 1) <= day <= date(2026, 10, 31)
            ):
                weeks[day - timedelta(days=day.weekday())].append(row)
    complete = [(start, sorted(rows, key=lambda r: r["local_date"]))
                for start, rows in sorted(weeks.items()) if len(rows) == 5]
    ordinary = [week for week in complete if all(row["campaign_active"] == "false" for row in week[1])]
    campaigns = [week for week in complete if all(row["campaign_active"] == "true" for row in week[1])]
    if not ordinary or len(campaigns) < 2:
        raise ValueError("El CSV no contiene las semanas completas requeridas")
    scenarios = dict(zip(("regular", "campaign_a", "campaign_b"), [ordinary[0], *campaigns[:2]]))
    demand = {
        key: tuple(max(0, int(row["requested_doses"]) - int(row["confirmed_appointments"])) for row in rows)
        for key, (_, rows) in scenarios.items()
    }
    regular = scenarios["regular"][1]
    capacity = tuple(max(0, int(row["capacity_doses"]) - int(row["confirmed_appointments"])) for row in regular)
    opening = int(regular[0]["usable_stock_doses"]) - int(regular[0]["committed_doses"])
    examples = json.loads(reference.read_text())
    budget = examples[1]["usable_stock_doses"] - examples[0]["usable_stock_doses"]
    # Relative deadlines are lab assumptions, not product shelf lives.
    lots = (Lot("opening", 0, 1, opening),
            Lot("receipt_midweek", 2, 2, budget, optional=True),
            Lot("receipt_endweek", 3, 4, budget, optional=True))
    return Study(capacity, lots, demand, "regular", budget, costs), {k: str(v[0]) for k, v in scenarios.items()}


def run(path, reference, costs=None):
    study, dates = make_study(path, reference, costs)
    arrivals = study.demands["regular"][0]
    session = study.capacity[0]
    queue = {
        name: simulate_queue(schedule, workers=1, service_slots=1, closes_at=session,
                             stock=study.lots[0].quantity)
        for name, schedule in (
            ("all_at_open", [0] * arrivals),
            ("one_per_slot", list(range(arrivals))),
            ("all_in_last_slot", [session - 1] * arrivals),
        )
    }
    return {
        "kind": "synthetic", "unit": "doses", "site": "sim-sede-sur", "vaccine": "sim-bcg",
        "csv_sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "reference_sha256": hashlib.sha256(reference.read_bytes()).hexdigest(),
        "scenario_start_dates": dates, "demands": study.demands, "remaining_capacity": study.capacity,
        "opening_doses": study.lots[0].quantity, "supply_limit": study.supply_limit,
        **compare_plans(study), "queue_in_abstract_slots": queue,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    parser.add_argument("--reference", type=Path, required=True)
    parser.add_argument("--costs", type=Path)
    args = parser.parse_args()
    costs = Costs(**json.loads(args.costs.read_text())) if args.costs else None
    print(json.dumps(run(args.csv, args.reference, costs), indent=2, allow_nan=False))
