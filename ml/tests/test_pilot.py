import csv
import unittest
from datetime import date, datetime, time, timedelta, timezone
from pathlib import Path
from tempfile import TemporaryDirectory

from ml.api import BOLIVIA
from ml.pilot import daily_reference, load, run, snapshot

FIELDS = (
    "local_date", "site_id", "vaccine_id", "source", "version", "available_at",
    "quality_status", "is_open", "applied_doses",
)


def synthetic_rows():
    start = date(2030, 1, 1)
    for offset in range(84):
        day = start + timedelta(days=offset)
        for site, scale in (("synthetic-a", 10), ("synthetic-b", 25)):
            # A closed Sunday, a real observed zero, a gap and a late correction.
            closed = day.weekday() == 6
            doses = 0 if closed or offset == 53 else scale * (day.weekday() + 1)
            quality = "missing" if offset == 55 else "complete"
            yield {
                "local_date": day.isoformat(), "site_id": site, "vaccine_id": "test-bcg",
                "source": "fixture", "version": 1,
                "available_at": datetime.combine(day, time(20), BOLIVIA).isoformat(),
                "quality_status": quality, "is_open": "false" if closed else "true",
                "applied_doses": "" if quality == "missing" else doses,
            }
    yield {
        "local_date": "2030-02-26", "site_id": "synthetic-a", "vaccine_id": "test-bcg",
        "source": "fixture", "version": 2, "available_at": "2030-03-12T06:00:00Z",
        "quality_status": "revised", "is_open": "true", "applied_doses": 900,
    }


def write_fixture(path, rows, fields=FIELDS):
    with path.open("w", newline="", encoding="utf-8") as stream:
        writer = csv.DictWriter(stream, fieldnames=fields)
        writer.writeheader()
        writer.writerows(rows)


class PilotTest(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / "pilot.csv"

    def test_two_site_replay_and_audit(self):
        write_fixture(self.path, synthetic_rows())
        cut = datetime(2030, 4, 1, tzinfo=timezone.utc)
        report = run(self.path, date(2030, 3, 1), cut, "synthetic")
        self.assertEqual(report["input_kind"], "synthetic")
        first, second = report["series"]
        self.assertEqual(first["days_with_revisions"], 1)
        self.assertEqual(second["days_with_revisions"], 0)
        self.assertEqual(first["days_visible"], 84)
        self.assertGreater(first["confirmed_zero_days"], first["closed_days"])
        for series in (first, second):
            self.assertEqual(set(series["horizons"]), {"1", "7", "14"})
            for report_horizon in series["horizons"].values():
                self.assertGreater(report_horizon["common_n"], 0)
                self.assertEqual(report_horizon["status"], "scored")

    def test_late_revision_cannot_change_earlier_prediction(self):
        rows = list(synthetic_rows())
        write_fixture(self.path, rows)
        revisions = load(self.path)[("synthetic-a", "test-bcg", "fixture")]
        target = date(2030, 3, 5)
        first = daily_reference(date(2030, 3, 4), target, revisions)
        self.assertEqual(first["seasonal_naive"], 20)
        write_fixture(self.path, rows[:-1])
        unamended = load(self.path)[("synthetic-a", "test-bcg", "fixture")]
        self.assertTrue(first.equals(daily_reference(date(2030, 3, 4), target, unamended)))
        later = datetime(2030, 3, 18, tzinfo=timezone.utc)
        revised_day = date(2030, 2, 26)
        self.assertEqual(snapshot(revisions, later)[revised_day].doses, 900)
        self.assertEqual(snapshot(unamended, later)[revised_day].doses, 20)

    def test_short_or_unavailable_series_refrains_from_scoring(self):
        write_fixture(self.path, list(synthetic_rows())[:1])
        report = run(self.path, date(2030, 1, 1), datetime(2030, 1, 3, tzinfo=timezone.utc), "synthetic")
        self.assertTrue(all(
            result == {"common_n": 0, "status": "insufficient_data"}
            for result in report["series"][0]["horizons"].values()
        ))

    def test_rejects_personal_columns_duplicates_and_wrong_units(self):
        first = next(synthetic_rows())
        for rows, fields in (
            ([{**first, "documento": "TEST"}], (*FIELDS, "documento")),
            ([first, first], FIELDS),
            ([{**first, "applied_doses": "12.5"}], FIELDS),
            ([{**first, "available_at": "2030-01-01T10:00:00"}], FIELDS),
            ([{**first, "is_open": "false"}], FIELDS),
            ([{**first, "quality_status": "missing"}], FIELDS),
        ):
            with self.subTest(fields=fields, rows=rows):
                write_fixture(self.path, rows, fields)
                with self.assertRaises(ValueError):
                    load(self.path)


if __name__ == "__main__":
    unittest.main()
