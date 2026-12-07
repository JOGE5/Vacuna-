"""Versioned WSGI read adapter for authorized, daily site forecasts."""
import json
from dataclasses import asdict, dataclass
from datetime import date, datetime, timezone
from math import isfinite
from urllib.parse import parse_qs
from zoneinfo import ZoneInfo

from .approvals import ModelApproval, is_sha256

SCHEMA_VERSION = "1.0"
BOLIVIA = ZoneInfo("America/La_Paz")
PATH = "/api/v1/predictions"
METRIC_UNITS = {"applied_doses": "doses", "arrivals": "people", "requested_doses": "doses"}


@dataclass(frozen=True)
class Principal:
    """Identity created by server-side middleware after credential verification."""

    permissions: frozenset[str]
    site_ids: frozenset[str]


@dataclass(frozen=True)
class Forecast:
    site_id: str
    series_id: str
    metric: str
    unit: str
    origin_at: datetime
    origin_date: date
    target_date: date
    horizon: int
    data_cutoff: datetime
    valid_until: datetime
    model_version: str
    prediction: float
    source: str
    artifact_sha256: str

    def __post_init__(self):
        if not all((self.site_id, self.series_id, self.model_version, self.source)):
            raise ValueError("Identificadores, modelo o fuente ausentes")
        if not is_sha256(self.artifact_sha256):
            raise ValueError("Huella de artefacto inválida")
        if METRIC_UNITS.get(self.metric) != self.unit:
            raise ValueError("Indicador y unidad incompatibles")
        timestamps = (self.origin_at, self.data_cutoff, self.valid_until)
        if any(timestamp.utcoffset() is None for timestamp in timestamps):
            raise ValueError("Se requiere zona horaria")
        if not self.data_cutoff <= self.origin_at < self.valid_until:
            raise ValueError("Tiempos del pronóstico incoherentes")
        if self.origin_at.astimezone(BOLIVIA).date() != self.origin_date:
            raise ValueError("La fecha de origen debe corresponder al calendario de Bolivia")
        if type(self.horizon) is not int or not 1 <= self.horizon <= 14:
            raise ValueError("Horizonte fuera del contrato diario")
        if (self.target_date - self.origin_date).days != self.horizon:
            raise ValueError("Horizonte y objetivo incoherentes")
        if type(self.prediction) not in {float, int} or not isfinite(self.prediction) or self.prediction < 0:
            raise ValueError("Valor del pronóstico inválido")

    def payload(self, approval, now):
        if not approval.permits(self, now):
            raise ValueError("Pronóstico sin aprobación vigente")
        fields = asdict(self)
        del fields["site_id"]
        validity = min(self.valid_until, approval.expires_at)
        if approval.revoked_at is not None:
            validity = min(validity, approval.revoked_at)
        fields["valid_until"] = validity
        for key in ("origin_at", "origin_date", "target_date", "data_cutoff", "valid_until"):
            fields[key] = fields[key].isoformat()
        return {
            "schema_version": SCHEMA_VERSION, "kind": "forecast", "status": "available",
            "scope": {"type": "site", "id": self.site_id}, "frequency": "daily",
            "quality": {"status": "validated", "interval_available": False,
                        "evidence_sha256": approval.evidence.sha256,
                        "policy_sha256": approval.evidence.policy_sha256},
            **fields,
        }


def create_app(identity, find_forecast, clock=lambda: datetime.now(timezone.utc), *, find_approval=None):
    """Resolve candidates and approvals from separate, host-controlled sources."""

    def app(environ, start_response):
        def respond(http_status, status, **payload):
            body = json.dumps(
                {"schema_version": SCHEMA_VERSION, "status": status, **payload},
                allow_nan=False,
            ).encode("utf-8")
            start_response(http_status, [
                ("Content-Type", "application/json"),
                ("Cache-Control", "private, no-store"),
                ("Content-Length", str(len(body))),
            ])
            return [body]

        if environ.get("PATH_INFO") != PATH:
            return respond("404 Not Found", "not_found")
        if environ.get("REQUEST_METHOD") != "GET":
            return respond("405 Method Not Allowed", "method_not_allowed")

        try:
            principal = identity(environ)
        except Exception:
            return respond("503 Service Unavailable", "error")
        if principal is None:
            return respond("401 Unauthorized", "unauthenticated")
        if "forecast:read" not in principal.permissions:
            return respond("403 Forbidden", "forbidden")

        try:
            query = parse_qs(environ.get("QUERY_STRING", ""), strict_parsing=True, max_num_fields=4)
            if set(query) != {"site_id", "series_id", "target_date", "horizon"}:
                raise ValueError("Parámetros inesperados")
            site, series, when, lead = (query[key] for key in ("site_id", "series_id", "target_date", "horizon"))
            site_id, = site
            series_id, = series
            day, = when
            duration, = lead
            horizon = int(duration)
            if str(horizon) != duration or not 1 <= horizon <= 14:
                raise ValueError("Horizonte diario inválido")
            target = date.fromisoformat(day)
            if target.isoformat() != day or max(len(site_id), len(series_id)) > 128:
                raise ValueError("Parámetros inválidos")
        except ValueError:
            return respond("400 Bad Request", "invalid_request")

        if site_id not in principal.site_ids:
            return respond("403 Forbidden", "forbidden")
        try:
            forecast = find_forecast(site_id, series_id, target, horizon)
            if forecast is None:
                return respond("200 OK", "unavailable", reason="no_validated_forecast")
            if not isinstance(forecast, Forecast):
                return respond("503 Service Unavailable", "error")
            if (forecast.site_id, forecast.series_id, forecast.target_date, forecast.horizon) != (site_id, series_id, target, horizon):
                return respond("503 Service Unavailable", "error")
            now = clock()
            if forecast.origin_at > now:
                return respond("200 OK", "unavailable", reason="future_origin")
            if forecast.valid_until <= now or target < now.astimezone(BOLIVIA).date():
                return respond("200 OK", "stale", reason="validity_expired")
            approval = find_approval(forecast) if find_approval is not None else None
            if not isinstance(approval, ModelApproval) or not approval.permits(forecast, now):
                return respond("200 OK", "unavailable", reason="model_not_approved")
            payload = forecast.payload(approval, now)
            return respond("200 OK", **payload)
        except Exception:
            return respond("503 Service Unavailable", "error")

    return app
