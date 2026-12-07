import unittest
from dataclasses import replace
from datetime import date, timedelta

from ml.logistics import Costs, Lot, Study, compare_plans, integer_quantity, replay
from ml.queue_simulation import simulate_queue
from ml.selection import Pair, SelectionPolicy, SelectionWindow, decide


class SelectionTest(unittest.TestCase):
    def setUp(self):
        self.policy = SelectionPolicy("fixture", "base", ("simple", "challenger"),
                                      3, 2, .8, .05, 2, .1)
        start = date(2030, 1, 1)
        self.windows = [
            SelectionWindow(begin, begin + timedelta(days=1), begin + timedelta(days=2), tuple(
                Pair(begin + timedelta(days=i), 10, {"base": 15, "simple": 12, "challenger": 12})
                for i in range(2)
            ), 2)
            for begin in (start, start + timedelta(days=4), start + timedelta(days=8))
        ]

    def test_publish_cutoff_same_pairs_and_deterministic_ties(self):
        end = self.windows[-1].available_on
        decision = decide(self.policy, self.windows, end)
        self.assertEqual(decision["selected"], "simple")
        self.assertEqual(decision["common_per_window"], [2, 2, 2])
        self.assertIsNone(decide(self.policy, self.windows, end - timedelta(days=1))["selected"])
        self.assertEqual(decide(self.policy, self.windows, end, degraded={"simple"})["selected"], "challenger")
        self.assertIsNone(decide(self.policy, self.windows, end, degraded={"base"})["selected"])

    def test_missing_actual_denominator_and_unstable_challenger(self):
        recent = self.windows[-1]
        incomplete = [*self.windows[:-1], replace(recent, observed=3)]
        self.assertEqual(decide(self.policy, incomplete, recent.available_on)["reason"], "baseline_coverage")
        unstable = replace(recent, pairs=tuple(
            replace(pair, predictions={"base": 15, "simple": 18, "challenger": 18}) for pair in recent.pairs
        ))
        result = decide(self.policy, [*self.windows[:-1], unstable], recent.available_on)
        self.assertEqual(result["selected"], "base")


class LogisticsTest(unittest.TestCase):
    def test_robust_splits_receipt_to_reduce_worst_shortage(self):
        study = Study((4, 4), (Lot("early", 0, 0, 4, True), Lot("late", 1, 1, 4, True)),
                      {"early": (4, 0), "late": (0, 4)}, "early", 4)
        plans = compare_plans(study)["plans"]
        self.assertEqual(plans["nominal"]["integer_receipts"], {"early": 4, "late": 0})
        self.assertEqual(plans["robust"]["integer_receipts"], {"early": 2, "late": 2})
        self.assertEqual(plans["robust"]["worst_unmet"], 2)
        self.assertEqual(integer_quantity(4.999999899999999), 5)
        self.assertEqual(integer_quantity(4.8), 4)

    def test_cost_objective_uses_only_supplied_rates(self):
        costs = Costs("test-unit", "algebra-fixture", shortage=1, expiry=0, additional=2)
        study = Study((1,), (Lot("optional", 0, 0, 1, True),),
                      {"base": (1,)}, "base", 1, costs)
        result = compare_plans(study)
        self.assertEqual(result["cost_source"], costs.source)
        self.assertEqual(result["plans"]["nominal"]["integer_receipts"], {"optional": 0})
        self.assertEqual(result["plans"]["robust"]["scenarios"]["base"]["cost"], 1)

    def test_expired_inventory_never_covers_later_demand(self):
        study = Study((0, 3), (Lot("earlier", 0, 0, 3), Lot("later", 1, 2, 4)),
                      {"base": (0, 4)}, "base", 0)
        result = replay(study, {})["base"]
        self.assertEqual(result, {"served": 3, "unmet": 1, "expired": 3, "usable_ending": 1})

    def test_queue_distinguishes_stock_and_time(self):
        a = simulate_queue([0, 0, 2, 2], workers=1, service_slots=1, closes_at=3, stock=2)
        self.assertEqual(a["served"], 2)
        self.assertEqual(a["unmet_stock"], 2)
        self.assertEqual(a["max_wait_slots"], 1)
        b = simulate_queue([2] * 4, workers=1, service_slots=1, closes_at=3, stock=10)
        self.assertEqual(b["unmet_capacity"], 3)


if __name__ == "__main__":
    unittest.main()
