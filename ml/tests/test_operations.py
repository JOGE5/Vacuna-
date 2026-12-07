import json
import unittest
from dataclasses import replace
from datetime import date, datetime, timezone
from wsgiref.util import setup_testing_defaults

from ml.api import PATH, Forecast, Principal, create_app
from ml.approvals import ModelApproval, ModelEvidence, ReviewCriteria
from ml.planning import Scenario, compare, simulate

UTC = timezone.utc


class PlanningTest(unittest.TestCase):
    def setUp(self):
        self.case = Scenario("escenario", 120, "doses", 110, 20, 100, 30, 25, 4, 30)

    def test_stock_capacity_and_replenishment(self):
        report = simulate(self.case)
        self.assertEqual(report["session"]["feasible_doses"], 90)
        self.assertEqual(report["session"]["unmet_doses"], 30)
        self.assertEqual(report["session"]["limiting_factors"], ["stock"])
        self.assertEqual(report["replenishment"]["inventory_position"], 120)
        self.assertEqual(report["replenishment"]["reorder_point"], 130)
        self.assertTrue(report["replenishment"]["review_needed"])

    def test_zero_is_distinct_from_missing_or_incompatible(self):
        for case in (
            replace(self.case, usable_stock_doses=0),
            replace(self.case, capacity_doses=0),
        ):
            report = simulate(case)["session"]
            self.assertEqual(report["feasible_doses"], 0)
            self.assertEqual(report["unmet_doses"], 120)
        for case in (
            replace(self.case, capacity_doses=None),
            replace(self.case, demand_unit="people"),
        ):
            report = simulate(case)["session"]
            self.assertEqual(report["status"], "unavailable")
            self.assertNotIn("unmet_doses", report)
        self.assertEqual(
            simulate(replace(self.case, lead_time_days=None))["replenishment"]["status"],
            "unavailable",
        )
        with self.assertRaises(ValueError):
            replace(self.case, capacity_doses=-1)

    def test_sensitivity_uses_explicit_scenario_and_keeps_capacity(self):
        improved = replace(self.case, scenario_id="más stock", usable_stock_doses=140)
        one, two = compare([self.case, improved])
        self.assertEqual(one["unmet_delta_vs_first"], 0)
        self.assertEqual(two["unmet_delta_vs_first"], -10)
        self.assertEqual(two["session"]["limiting_factors"], ["capacity"])


class ApiTest(unittest.TestCase):
    def setUp(self):
        self.now = datetime(2030, 1, 4, 12, tzinfo=UTC)
        self.forecast = Forecast(
            "sede-a", "serie-bcg", "applied_doses", "doses",
            datetime(2030, 1, 4, 5, tzinfo=UTC), date(2030, 1, 4),
            date(2030, 1, 5), 1, datetime(2030, 1, 4, 3, tzinfo=UTC),
            datetime(2030, 1, 5, 18, tzinfo=UTC), "fixture-1", 120, "fixture", "b" * 64,
        )
        self.principal = Principal(frozenset({"forecast:read"}), frozenset({"sede-a"}))
        self.calls = []
        self.evidence = ModelEvidence(
            "sede-a", "serie-bcg", "fixture-1", "applied_doses", "fixture",
            "observed_site_holdout", "a" * 64, datetime(2030, 1, 2, tzinfo=UTC),
            1, 40, 36, 7, 10, "b" * 64, "c" * 64,
        )
        self.criteria = ReviewCriteria(25, 0.8, 0.1)
        self.approval = ModelApproval(
            self.evidence, self.criteria, "revisor-fixture",
            datetime(2030, 1, 3, tzinfo=UTC), datetime(2030, 2, 3, tzinfo=UTC),
        )

    def request(self, *, query="site_id=sede-a&series_id=serie-bcg&target_date=2030-01-05&horizon=1",
                method="GET"):
        environ = {}
        setup_testing_defaults(environ)
        environ.update(
            PATH_INFO=PATH, REQUEST_METHOD=method, QUERY_STRING=query,
            HTTP_X_FORECAST_ROLE="admin", HTTP_X_SITE_ID="sede-a",
        )
        request_result = []
        app = create_app(
            lambda _: self.principal, self.lookup, lambda: self.now,
            find_approval=lambda _: self.approval,
        )
        body = b"".join(app(environ, lambda status, headers: request_result.extend([status, headers])))
        return request_result[0].split()[0], dict(request_result[1]), json.loads(body)

    def lookup(self, site, series, target, horizon):
        self.calls.append((site, series, target, horizon))
        if isinstance(self.forecast, Exception):
            raise self.forecast
        return self.forecast

    def test_success_contains_full_scope_and_no_cache(self):
        code, headers, payload = self.request()
        self.assertEqual(code, "200")
        self.assertEqual(headers["Cache-Control"], "private, no-store")
        self.assertEqual(payload["scope"], {"type": "site", "id": "sede-a"})
        self.assertEqual(payload["schema_version"], "1.0")
        self.assertEqual(payload["kind"], "forecast")
        self.assertEqual(payload["prediction"], 120)

    def test_only_verified_permission_and_assigned_site_can_query(self):
        self.principal = None
        self.assertEqual(self.request()[0], "401")
        self.principal = Principal(frozenset(), frozenset({"sede-a"}))
        self.assertEqual(self.request()[0], "403")
        self.principal = Principal(frozenset({"forecast:read"}), frozenset({"sede-b"}))
        self.assertEqual(self.request()[0], "403")
        self.assertFalse(self.calls)

    def test_bad_date_duplicate_and_scope_are_rejected_before_query(self):
        for query in (
            "site_id=sede-a&series_id=serie-bcg&target_date=2030-02-31&horizon=1",
            "site_id=sede-a&site_id=sede-b&series_id=serie-bcg&target_date=2030-01-05&horizon=1",
            "scope=national&site_id=sede-a&series_id=serie-bcg&target_date=2030-01-05&horizon=1",
            "site_id=sede-a&series_id=serie-bcg&target_date=2030-01-05",
            "site_id=sede-a&series_id=serie-bcg&target_date=2030-01-05&horizon=15",
        ):
            self.assertEqual(self.request(query=query)[0], "400")
        self.assertEqual(self.request(method="POST")[0], "405")
        self.assertFalse(self.calls)

    def test_expiration_no_data_backend_failure_and_mismatched_forecast(self):
        for forecast, code, status in (
            (replace(self.forecast, valid_until=self.now), "200", "stale"),
            (None, "200", "unavailable"),
            (RuntimeError("detalle interno"), "503", "error"),
            (replace(self.forecast, site_id="sede-b"), "503", "error"),
            ({"scope": "national"}, "503", "error"),
        ):
            with self.subTest(status=status):
                self.forecast = forecast
                actual, _, payload = self.request()
                self.assertEqual((actual, payload["status"]), (code, status))
                self.assertNotIn("prediction", payload)

    def test_candidate_is_not_automatically_validated(self):
        approved = self.approval
        for approval in (
            None,
            replace(approved, revoked_at=self.now),
            replace(approved, expires_at=self.now),
            replace(approved, evidence=replace(self.evidence, horizon=7)),
            replace(approved, evidence=replace(self.evidence, source="other")),
            replace(approved, evidence=replace(self.evidence, artifact_sha256="c" * 64)),
        ):
            with self.subTest(approval=approval):
                self.approval = approval
                _, _, payload = self.request()
                self.assertEqual(payload["reason"], "model_not_approved")
                self.assertNotIn("prediction", payload)

    def test_response_cannot_outlive_the_approval(self):
        approval_end = datetime(2030, 1, 5, 11, tzinfo=UTC)
        self.approval = replace(self.approval, expires_at=approval_end)
        _, _, payload = self.request()
        self.assertEqual(payload["valid_until"], approval_end.isoformat())
        self.assertEqual(payload["quality"]["evidence_sha256"], self.evidence.sha256)

    def test_no_approval_for_synthetic_or_failed_benchmark(self):
        for evidence in (
            replace(self.evidence, kind="synthetic"),
            replace(self.evidence, mae=11),
            replace(self.evidence, comparable=15),
        ):
            self.assertEqual(self.criteria.assess(evidence)["status"], "ineligible")
            with self.assertRaises(ValueError):
                replace(self.approval, evidence=evidence)

    def test_incoherent_forecast_rejected(self):
        for fields in (
            {"unit": "people"}, {"horizon": 7}, {"prediction": float("nan")},
            {"origin_date": date(2030, 1, 3)}, {"data_cutoff": self.now},
        ):
            with self.subTest(fields=fields), self.assertRaises(ValueError):
                replace(self.forecast, **fields)


if __name__ == "__main__":
    unittest.main()
