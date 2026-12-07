import unittest
from unittest.mock import patch

import numpy as np
import pandas as pd

from ml.benchmark import DESIGNS, features, reference_predictions
from ml.level_experiment import (
    calibration_radius, change_alerts, fit_ets, fit_forest, interval_and_reserve, windows,
)


class LevelExperimentTest(unittest.TestCase):
    def test_selection_and_calibration_respect_availability_gaps(self):
        for frequency, test, horizon, delay in (("D", "2022-06-12", 14, 2), ("M", "2024-01", 3, 0)):
            cutoff = pd.Period(test, freq=frequency)
            folds = windows(cutoff, horizon, frequency, cutoff + 40, delay)
            selection_end = folds[2][2] - 1
            calibration_start = folds[3][1]
            calibration_end = folds[3][2] - 1
            self.assertLessEqual(selection_end, calibration_start - horizon - delay)
            self.assertLessEqual(calibration_end, cutoff - horizon - delay)
            self.assertEqual(folds[-1][1], cutoff)

    def test_relative_targets_discard_unknown_rolling_level(self):
        index = pd.period_range("2025-01-01", periods=30, freq="D")
        series = pd.Series(100.0, index=index)
        frame, _ = features(series, 1, 0, 7)
        refs = reference_predictions(series, frame, 1, 0, 7)
        with patch("ml.level_experiment.make_forest") as factory:
            factory.return_value.fit.return_value = factory.return_value
            factory.return_value.predict.return_value = np.array([1.0])
            predicted, _, _ = fit_forest(
                "rf_normalized", series.iloc[:20], frame, refs, index[20:21], DESIGNS["D"], "D",
            )
        train_x, target = factory.return_value.fit.call_args.args
        self.assertEqual(len(train_x), 19)
        self.assertTrue(target.eq(1).all())
        self.assertEqual(predicted[0], 100)

    def test_ets_future_changes_do_not_affect_fixed_horizon(self):
        index = pd.period_range("2025-01-01", periods=65, freq="D")
        series = pd.Series(30 + np.sin(np.arange(len(index)) / 2), index=index)
        target = index[58:59]
        changed = series.copy()
        changed.loc[index[52]:] += 1000
        for name in ("ets_additive", "holt_winters_damped"):
            a, _, _ = fit_ets(name, series, index[45], target, 7, 7, 0)
            b, _, _ = fit_ets(name, changed, index[45], target, 7, 7, 0)
            self.assertAlmostEqual(a[0], b[0])

    def test_calibration_and_capacity_stress(self):
        self.assertIsNone(calibration_radius([1, 2]))
        calibration = pd.DataFrame({"actual": [10] * 10, "candidate": [12] * 10})
        holdout = pd.DataFrame({"actual": [10, 12], "candidate": [10, 10]})
        report = interval_and_reserve(calibration, holdout, "candidate", planning_limit=11)
        self.assertEqual(report["radius"], 2)
        self.assertEqual(report["coverage"], 1)
        self.assertEqual(report["hypothetical_reserve"]["upper"], {
            "planned_doses": 24, "unmet_doses": 1, "unspent_doses": 3,
        })
        self.assertEqual(len(list(change_alerts(pd.Series([9, 9, 9]), 2))), 1)


if __name__ == "__main__":
    unittest.main()
