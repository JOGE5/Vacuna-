import csv
import unittest
from collections import Counter
from pathlib import Path
from tempfile import TemporaryDirectory

from ml.pilot import FINAL, load
from ml.synthetic_pilot import END, PROFILES, START, write_csv

DATASET = Path(__file__).resolve().parents[2] / "datos" / "piloto_vacunaplus_sintetico.csv"


class SyntheticPilotTest(unittest.TestCase):
    def test_committed_dataset_is_reproducible_and_matches_pilot_contract(self):
        with TemporaryDirectory() as directory:
            rebuilt = Path(directory) / "pilot.csv"
            write_csv(rebuilt)
            self.assertEqual(rebuilt.read_bytes(), DATASET.read_bytes())
        groups = load(DATASET)
        self.assertEqual(len(groups), len(PROFILES))
        for records in groups.values():
            self.assertEqual(len(records), (END - START).days + 1)
            self.assertEqual((min(records), max(records)), (START, END))
            self.assertTrue(any(len(versions) > 1 for versions in records.values()))

    def test_final_counts_reconcile_and_scenarios_are_present(self):
        statuses = Counter()
        cases = Counter()
        with DATASET.open(newline="", encoding="utf-8") as stream:
            for row in csv.DictReader(stream):
                quality = row["quality_status"]
                statuses[quality] += 1
                if quality == "missing":
                    self.assertEqual(row["applied_doses"], "")
                if quality not in FINAL:
                    continue
                doses = int(row["applied_doses"])
                stock = int(row["usable_stock_doses"])
                capacity = int(row["capacity_doses"])
                attended = int(row["attended_people"])
                confirmed = int(row["confirmed_appointments"])
                booked = int(row["arrivals_with_appointment"])
                walk_ins = int(row["arrivals_without_appointment"])
                self.assertLessEqual(confirmed, int(row["unique_requests"]))
                self.assertLessEqual(booked, confirmed)
                self.assertLessEqual(attended, booked + walk_ins)
                self.assertLessEqual(int(row["committed_doses"]), min(stock, confirmed))
                self.assertEqual(doses, min(attended, capacity, stock))
                self.assertEqual(attended, doses + int(row["not_vaccinated_people"]))
                if row["is_open"] == "false":
                    cases["closed"] += 1
                    self.assertEqual((attended, capacity, doses), (0, 0, 0))
                if row["is_open"] == "true" and doses == 0 and stock == 0 and attended > 0:
                    cases["stockout"] += 1
                if row["campaign_active"] == "true":
                    cases["campaign"] += 1
        self.assertEqual(set(statuses), {"complete", "partial", "revised", "missing"})
        self.assertEqual(statuses["partial"], statuses["revised"])
        self.assertEqual(set(cases), {"closed", "stockout", "campaign"})


if __name__ == "__main__":
    unittest.main()
