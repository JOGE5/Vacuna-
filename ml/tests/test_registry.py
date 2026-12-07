import json
import sqlite3
import unittest
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from dataclasses import replace
from datetime import date, datetime, timezone
from pathlib import Path
from tempfile import TemporaryDirectory
from wsgiref.util import setup_testing_defaults

from ml.api import Forecast, Principal, create_app
from ml.approvals import ModelEvidence, ReviewCriteria
from ml.model_registry import ModelRegistry, Reviewer
from ml.selection import approved_choice

UTC = timezone.utc
FIXTURE = Path(__file__).resolve().parents[2] / "app/test/fixtures/forecast_v1_available.json"


class RegistryTest(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.file = Path(directory.name) / "registry.sqlite"
        self.now = datetime(2030, 1, 4, 4, tzinfo=UTC)
        self.registry = ModelRegistry(self.file, clock=lambda: self.now)
        self.actor = Reviewer("fixture-reviewer", frozenset({"model:approve", "model:revoke", "model:audit"}),
                              frozenset({"sede-fixture"}))
        self.artifact, self.policy = "b" * 64, "c" * 64
        self.criteria = ReviewCriteria(25, .8, .1)
        self.registry.register_version("fixture-1", self.artifact, self.policy, {"method": "seasonal"}, self.criteria)
        self.evidence = ModelEvidence(
            "sede-fixture", "bcg-applied", "fixture-1", "applied_doses", "source-fixture",
            "observed_site_holdout", "a" * 64, datetime(2030, 1, 2, tzinfo=UTC),
            1, 40, 36, 7, 10, self.artifact, self.policy,
        )
        self.evidence_id = self.registry.record_evaluation(self.evidence)
        self.expiry = datetime(2030, 1, 5, 11, tzinfo=UTC)
        self.forecast = Forecast(
            "sede-fixture", "bcg-applied", "applied_doses", "doses",
            datetime(2030, 1, 4, 5, tzinfo=UTC), date(2030, 1, 4), date(2030, 1, 5),
            1, datetime(2030, 1, 4, 3, tzinfo=UTC), datetime(2030, 1, 5, 18, tzinfo=UTC),
            "fixture-1", 120, "source-fixture", self.artifact,
        )

    def response(self, registry=None, horizon=1):
        reader = Principal(frozenset({"forecast:read"}), self.actor.site_ids)
        app = create_app(lambda _: reader, lambda *_: self.forecast, lambda: self.now,
                         find_approval=(registry or self.registry).find_approval)
        environ = {}
        setup_testing_defaults(environ)
        environ.update(PATH_INFO="/api/v1/predictions",
                       QUERY_STRING=f"site_id=sede-fixture&series_id=bcg-applied&target_date=2030-01-05&horizon={horizon}")
        headers = []
        body = b"".join(app(environ, lambda status, response_headers: headers.append((status, response_headers))))
        self.assertEqual(dict(headers[0][1])["Cache-Control"], "private, no-store")
        return headers[0][0].split()[0], json.loads(body)

    def test_api_approve_restart_and_revoke(self):
        self.registry.approve("decision-fixture", self.evidence_id, self.actor, self.expiry)
        # Same decision ID is safe to retry. No second audit row is inserted.
        self.registry.approve("decision-fixture", self.evidence_id, self.actor, self.expiry)
        reopened = ModelRegistry(self.file, clock=lambda: self.now)
        self.now = datetime(2030, 1, 4, 12, tzinfo=UTC)
        code, payload = self.response(reopened)
        self.assertEqual(code, "200")
        self.assertEqual(payload, json.loads(FIXTURE.read_text()))
        self.assertEqual(self.response(reopened, horizon=7)[0], "503")
        self.assertEqual(len(reopened.history("fixture-1", self.actor)), 1)
        reopened.revoke("decision-fixture", self.actor, "Retiro de la fixture")
        _, unavailable = self.response()
        self.assertEqual(unavailable["reason"], "model_not_approved")
        self.assertNotIn("prediction", unavailable)
        decision, = self.registry.history("fixture-1", self.actor)
        self.assertEqual(decision["revoked_by"], self.actor.reviewer_id)

    def test_selector_fallback_needs_own_approval_and_matching_request(self):
        self.registry.approve("baseline", self.evidence_id, self.actor, self.expiry)
        self.now = datetime(2030, 1, 4, 12, tzinfo=UTC)
        decision = {"status": "recommend_for_review", "selected": "challenger", "fallback": "fixture-1"}
        forecasts = {"fixture-1": self.forecast, "challenger": replace(self.forecast, model_version="challenger")}
        lookup = dict(site_id=self.forecast.site_id, series_id=self.forecast.series_id,
                      target=self.forecast.target_date, horizon=1)
        self.assertEqual(approved_choice(decision, forecasts, self.registry, self.now, **lookup), self.forecast)
        self.assertIsNone(approved_choice(
            decision, forecasts, self.registry, self.now, **{**lookup, "site_id": "other"}
        ))
        self.registry.revoke("baseline", self.actor, "Retiro")
        self.assertIsNone(approved_choice(decision, forecasts, self.registry, self.now, **lookup))

    def test_versions_and_source_scopes_are_immutable(self):
        with self.assertRaises(ValueError):
            self.registry.register_version("fixture-1", self.artifact, self.policy, {"method": "seasonal"},
                                           replace(self.criteria, minimum_comparable=1))
        with self.assertRaises(ValueError):
            self.registry.record_evaluation(replace(self.evidence, policy_sha256="d" * 64))
        with self.assertRaises(ValueError):
            self.registry.record_evaluation(replace(self.evidence, artifact_sha256="d" * 64))
        with self.assertRaises(sqlite3.IntegrityError):
            with closing(self.registry.connect()) as db, db:
                db.execute("UPDATE model_versions SET recorded_at = 'changed'")
        self.assertFalse(self.registry.find_approval(replace(self.forecast, artifact_sha256="d" * 64)))

    def test_permissions_and_concurrent_approval(self):
        outsider = replace(self.actor, site_ids=frozenset({"other"}))
        with self.assertRaises(PermissionError):
            self.registry.approve("denied", self.evidence_id, outsider, self.expiry)

        def approve(key):
            try:
                self.registry.approve(key, self.evidence_id, self.actor, self.expiry)
                return True
            except ValueError:
                return False

        with ThreadPoolExecutor(max_workers=2) as executor:
            self.assertEqual(sorted(executor.map(approve, ("decision-a", "decision-b"))), [False, True])
        self.assertEqual(self.registry.history("fixture-1", outsider), [])

    def test_failed_or_synthetic_evidence_cannot_be_approved(self):
        for evidence in (replace(self.evidence, kind="synthetic"), replace(self.evidence, mae=11)):
            identifier = self.registry.record_evaluation(evidence)
            with self.assertRaises(ValueError):
                self.registry.approve("rejected", identifier, self.actor, self.expiry)
        self.assertEqual(self.registry.history("fixture-1", self.actor), [])


if __name__ == "__main__":
    unittest.main()
