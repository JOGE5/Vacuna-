import csv
import json
import unittest
from pathlib import Path

from jsonschema import Draft202012Validator, ValidationError

ROOT = Path(__file__).resolve().parents[2]
CONTRACTS = ROOT / "docs/predictive-engine/contracts"


def validator(name):
    schema = json.loads((CONTRACTS / name).read_text())
    Draft202012Validator.check_schema(schema)
    return Draft202012Validator(schema, format_checker=Draft202012Validator.FORMAT_CHECKER)


class WireContractTest(unittest.TestCase):
    def test_forecast_fixture_matches_schema_and_invalid_status_hides_value(self):
        verify = validator("forecast-v1.schema.json")
        fixture = ROOT / "app/test/fixtures/forecast_v1_available.json"
        payload = json.loads(fixture.read_text())
        verify.validate(payload)
        verify.validate({"schema_version": "1.0", "status": "unavailable", "reason": "model_not_approved"})
        for malformed in (
            {**payload, "unit": "people"},
            {**payload, "status": "stale"},
            {**payload, "origin_at": "2030-01-04T06:00:00"},
            {**payload, "artifact_sha256": ""},
        ):
            with self.subTest(malformed=malformed), self.assertRaises(ValidationError):
                verify.validate(malformed)

    def test_synthetic_csv_rows_match_typed_site_schema(self):
        verify = validator("daily-site-aggregate-v1.schema.json")
        with (ROOT / "datos/piloto_vacunaplus_sintetico.csv").open(newline="") as stream:
            for row in csv.DictReader(stream):
                converted = {}
                for key, value in row.items():
                    expected = verify.schema["properties"][key]["type"]
                    if not value:
                        converted[key] = None
                    elif "integer" in expected:
                        converted[key] = int(value)
                    elif "boolean" in expected:
                        converted[key] = value == "true"
                    else:
                        converted[key] = value
                verify.validate(converted)
        with self.assertRaises(ValidationError):
            verify.validate({**converted, "patient_name": "Fixture"})
        with self.assertRaises(ValidationError):
            verify.validate({**converted, "quality_status": "missing", "applied_doses": 0})


if __name__ == "__main__":
    unittest.main()
