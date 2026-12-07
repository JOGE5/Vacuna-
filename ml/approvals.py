"""Review metadata passed from the trusted publication registry."""
import re
from dataclasses import dataclass
from datetime import datetime
from math import isfinite


def is_sha256(value):
    return isinstance(value, str) and re.fullmatch("[0-9a-f]{64}", value) is not None


@dataclass(frozen=True)
class ModelEvidence:
    site_id: str
    series_id: str
    model_version: str
    metric: str
    source: str
    kind: str
    sha256: str
    evaluated_through: datetime
    horizon: int
    observed: int
    comparable: int
    mae: float
    baseline_mae: float
    artifact_sha256: str
    policy_sha256: str

    def __post_init__(self):
        if not all((self.site_id, self.series_id, self.model_version, self.metric, self.source)):
            raise ValueError("Falta identificar serie, modelo, objetivo o fuente")
        if not all(is_sha256(value) for value in (self.sha256, self.artifact_sha256, self.policy_sha256)):
            raise ValueError("Huella de evidencia o de artefacto inválida")
        if self.evaluated_through.utcoffset() is None or not 1 <= self.horizon <= 14:
            raise ValueError("Corte u horizonte de evidencia inválido")
        if not 0 < self.comparable <= self.observed:
            raise ValueError("Muestra comparable inválida")
        if not all(isfinite(value) and value >= 0 for value in (self.mae, self.baseline_mae)):
            raise ValueError("Métrica inválida")


@dataclass(frozen=True)
class ReviewCriteria:
    minimum_comparable: int
    minimum_coverage: float
    minimum_relative_improvement: float

    def __post_init__(self):
        if self.minimum_comparable < 1 or not 0 < self.minimum_coverage <= 1:
            raise ValueError("Criterio de cobertura inválido")
        if not isfinite(self.minimum_relative_improvement):
            raise ValueError("Criterio de mejora inválido")

    def assess(self, evidence):
        coverage = evidence.comparable / evidence.observed
        improvement = (
            (evidence.baseline_mae - evidence.mae) / evidence.baseline_mae
            if evidence.baseline_mae > 0 else None
        )
        failures = []
        if evidence.kind != "observed_site_holdout":
            failures.append("requires_observed_site_holdout")
        if evidence.comparable < self.minimum_comparable or coverage < self.minimum_coverage:
            failures.append("insufficient_coverage")
        if improvement is None or improvement < self.minimum_relative_improvement:
            failures.append("baseline_criterion")
        return {
            "status": "ineligible" if failures else "eligible_for_review",
            "coverage": coverage, "relative_improvement": improvement, "failures": failures,
        }


@dataclass(frozen=True)
class ModelApproval:
    evidence: ModelEvidence
    criteria: ReviewCriteria
    reviewer_id: str
    reviewed_at: datetime
    expires_at: datetime
    revoked_at: datetime | None = None

    def __post_init__(self):
        if not self.reviewer_id.strip():
            raise ValueError("Se requiere una decisión registrada por un revisor")
        dates = [self.reviewed_at, self.expires_at]
        if self.revoked_at is not None:
            dates.append(self.revoked_at)
        if any(item.utcoffset() is None for item in dates):
            raise ValueError("Marcas de revisión sin zona horaria")
        if not self.evidence.evaluated_through <= self.reviewed_at < self.expires_at:
            raise ValueError("Vigencia de revisión inválida")
        if self.revoked_at is not None and self.revoked_at < self.reviewed_at:
            raise ValueError("Revocación anterior a la revisión")
        if self.criteria.assess(self.evidence)["status"] != "eligible_for_review":
            raise ValueError("La evidencia no satisface los criterios de revisión")

    def permits(self, forecast, now):
        fields = ("site_id", "series_id", "model_version", "metric", "source", "horizon", "artifact_sha256")
        return (
            all(getattr(self.evidence, field) == getattr(forecast, field) for field in fields)
            and self.reviewed_at <= forecast.origin_at <= now < self.expires_at
            and (self.revoked_at is None or now < self.revoked_at)
        )
