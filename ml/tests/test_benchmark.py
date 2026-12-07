import math
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np
import pandas as pd
from threadpoolctl import threadpool_limits

from ml.benchmark import DESIGNS, MODELS, Design, evaluate, features, metrics
from ml.data import load_series

ROOT = Path(__file__).resolve().parents[2]


class BenchmarkTest(unittest.TestCase):
    def setUp(self):
        days = pd.period_range("2021-01-01", periods=180, freq="D")
        self.series = pd.Series(np.arange(len(days), dtype=float), index=days, name="actual")

    def test_calendar_gap_and_real_zero(self):
        self.series.iloc[1] = np.nan
        frame, _ = features(self.series, 1, 0, 7)
        self.assertEqual(frame.iloc[7].same_season_1, 0)
        self.assertTrue(math.isnan(frame.iloc[8].same_season_1))

    def test_fixed_origin_features_ignore_future_even_with_delay(self):
        for h in (1, 7, 14):
            for delay in (0, 2):
                with self.subTest(h=h, delay=delay):
                    target = self.series.index[80]
                    masked = self.series.copy()
                    masked.loc[target - h - delay + 1:] = 99_999
                    original, _ = features(self.series, h, delay, 7)
                    changed, _ = features(masked, h, delay, 7)
                    pd.testing.assert_series_equal(original.loc[target], changed.loc[target])

    def test_train_and_first_forecast_ignore_other_future_labels(self):
        test_start = self.series.index[156]
        self.series.iloc[159] = np.nan
        altered = self.series.copy()
        # Keep the first target and alter the next six dates. No held-out origin
        # until t+6 can use any value from the held-out horizon.
        altered.loc[test_start + 1:test_start + 6] += 1_000_000
        design = Design(7, 14, 30, (7,))
        with threadpool_limits(limits=1):
            report, rows = evaluate(self.series, test_start, design, 7, explain=False)
            other, changed = evaluate(altered, test_start, design, 7, explain=False)
        pd.testing.assert_frame_equal(
            rows.loc[test_start:test_start + 6, list(MODELS)],
            changed.loc[test_start:test_start + 6, list(MODELS)],
        )
        self.assertEqual(report["validation_mean_mae"], other["validation_mean_mae"])
        self.assertEqual(report["selected_before_test"], other["selected_before_test"])
        self.assertLessEqual(
            pd.Period(report["folds"]["validation_3"]["target_end"], freq="D"),
            pd.Period(report["folds"]["test"]["train_cutoff"], freq="D"),
        )
        self.assertTrue(math.isnan(rows.loc[test_start + 3, "actual"]))
        counts = {model["n"] for model in report["scores"]["test"].values()}
        self.assertEqual(counts, {int(rows.loc[test_start:].common_sample.sum())})

    def test_insufficient_returns_no_fit(self):
        with self.assertRaisesRegex(ValueError, "Datos insuficientes"):
            evaluate(self.series, self.series.index[110], DESIGNS["D"], 14, explain=False)

    def test_invalid_input(self):
        rows = (
            "2021-01-01,5,doses\n2021-01-01,6,doses\n",
            "2021-02-30,5,doses\n",
            "2021-01-01,-1,doses\n",
            "2021-01-01,5,people\n",
            "2021-01-01,0.5,doses\n",
            "2021-01-01,,doses\n",
            "2021-01-01,inf,doses\n",
        )
        with TemporaryDirectory() as work:
            file = Path(work) / "test.csv"
            for bad in rows:
                with self.subTest(bad=bad):
                    file.write_text("fecha,dosis,unit\n" + bad)
                    with self.assertRaises(ValueError):
                        load_series(file)

    def test_mae_2297_15_on_actual_repository_series(self):
        series, audit = load_series(ROOT / "datos" / "afluencia_bolivia_diaria.csv")
        pairs = series.to_frame().assign(weekly=series.shift(7)).loc["2022-06-12":].dropna()
        stats = metrics(pairs.actual, pairs.weekly, observed=118)
        self.assertEqual(stats["n"], 118)
        self.assertAlmostEqual(stats["mae"], 2297.1525423728813)
        self.assertEqual(audit["observed"], 589)
        self.assertEqual(len(audit["missing_periods"]), 23)


if __name__ == "__main__":
    unittest.main()
