"""Persistent publication registry. Only trusted server code may write it."""
import hashlib
import json
import sqlite3
from contextlib import closing
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from pathlib import Path

from .approvals import ModelApproval, ModelEvidence, ReviewCriteria, is_sha256

SCHEMA = """
CREATE TABLE IF NOT EXISTS model_versions (
    version TEXT PRIMARY KEY,
    artifact_sha256 TEXT NOT NULL,
    policy_sha256 TEXT NOT NULL,
    recorded_at TEXT NOT NULL,
    metadata TEXT NOT NULL,
    criteria TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS evaluations (
    id TEXT PRIMARY KEY,
    version TEXT NOT NULL REFERENCES model_versions(version),
    evidence TEXT NOT NULL,
    recorded_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS approvals (
    seq INTEGER PRIMARY KEY,
    decision_id TEXT NOT NULL UNIQUE,
    scope TEXT NOT NULL,
    evaluation_id TEXT NOT NULL REFERENCES evaluations(id),
    actor TEXT NOT NULL,
    reviewed_at TEXT NOT NULL,
    expires_at TEXT NOT NULL,
    criteria TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS approvals_scope ON approvals(scope, seq);
CREATE TABLE IF NOT EXISTS revocations (
    decision_id TEXT PRIMARY KEY REFERENCES approvals(decision_id),
    actor TEXT NOT NULL,
    recorded_at TEXT NOT NULL,
    reason TEXT NOT NULL
);
"""
TABLES = ("model_versions", "evaluations", "approvals", "revocations")


def timestamp(value):
    if value.utcoffset() is None:
        raise ValueError("La marca de tiempo requiere zona horaria")
    return value.astimezone(timezone.utc).isoformat(timespec="microseconds")


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False)


def scope(record):
    return canonical([record.site_id, record.series_id, record.model_version, record.metric,
                      record.source, record.horizon, record.artifact_sha256])


def parse_evidence(record):
    data = json.loads(record)
    data["evaluated_through"] = datetime.fromisoformat(data["evaluated_through"])
    return ModelEvidence(**data)


@dataclass(frozen=True)
class Reviewer:
    reviewer_id: str
    permissions: frozenset[str]
    site_ids: frozenset[str]

    def require(self, permission, site_id):
        if not self.reviewer_id.strip() or permission not in self.permissions or site_id not in self.site_ids:
            raise PermissionError("El revisor no está autorizado para esta sede y acción")


class ModelRegistry:
    def __init__(self, path, clock=lambda: datetime.now(timezone.utc)):
        self.path = Path(path)
        self.clock = clock
        try:
            self.path.touch(mode=0o600, exist_ok=False)
        except FileExistsError:
            pass
        with closing(self.connect()) as db, db:
            version = db.execute("PRAGMA user_version").fetchone()[0]
            if version == 1:
                return
            if version != 0:
                raise ValueError("Versión de registro incompatible")
            db.executescript("BEGIN IMMEDIATE;\n" + SCHEMA)
            for table in TABLES:
                for action in ("UPDATE", "DELETE"):
                    db.execute(f"""
                        CREATE TRIGGER IF NOT EXISTS {table}_immutable_{action}
                        BEFORE {action} ON {table}
                        BEGIN SELECT RAISE(ABORT, 'append-only registry'); END
                    """)
            db.execute("PRAGMA user_version = 1")

    def connect(self):
        db = sqlite3.connect(self.path, timeout=10)
        db.row_factory = sqlite3.Row
        db.execute("PRAGMA foreign_keys = ON")
        return db

    def register_version(self, version, artifact_sha256, policy_sha256, metadata, criteria):
        if not version or not all(is_sha256(v) for v in (artifact_sha256, policy_sha256)):
            raise ValueError("Identificador o huella de versión inválidos")
        if not isinstance(criteria, ReviewCriteria):
            raise TypeError("Se requieren criterios previos de aprobación")
        payload = (artifact_sha256, policy_sha256, canonical(metadata), canonical(asdict(criteria)))
        with closing(self.connect()) as db, db:
            db.execute("BEGIN IMMEDIATE")
            existing = db.execute(
                "SELECT artifact_sha256, policy_sha256, metadata, criteria FROM model_versions WHERE version = ?",
                (version,),
            ).fetchone()
            if existing is not None:
                if tuple(existing) != payload:
                    raise ValueError("La versión ya se registró con otro contenido")
                return
            db.execute(
                "INSERT INTO model_versions VALUES (?, ?, ?, ?, ?, ?)",
                (version, *payload[:2], timestamp(self.clock()), *payload[2:]),
            )

    def record_evaluation(self, evidence):
        fields = asdict(evidence)
        fields["evaluated_through"] = timestamp(evidence.evaluated_through)
        payload = canonical(fields)
        evidence_id = hashlib.sha256(payload.encode()).hexdigest()
        with closing(self.connect()) as db, db:
            version = db.execute(
                "SELECT artifact_sha256, policy_sha256 FROM model_versions WHERE version = ?", (evidence.model_version,),
            ).fetchone()
            if version is None or tuple(version) != (evidence.artifact_sha256, evidence.policy_sha256):
                raise ValueError("La evidencia no corresponde al artefacto y política registrados")
            db.execute(
                "INSERT INTO evaluations VALUES (?, ?, ?, ?) ON CONFLICT(id) DO NOTHING",
                (evidence_id, evidence.model_version, payload, timestamp(self.clock())),
            )
        return evidence_id

    @staticmethod
    def _latest(db, scope_key):
        return db.execute(
            """SELECT a.*, r.recorded_at AS revoked_at, e.evidence
               FROM approvals a JOIN evaluations e ON e.id = a.evaluation_id
               LEFT JOIN revocations r ON a.decision_id = r.decision_id
               WHERE a.scope = ? ORDER BY a.seq DESC LIMIT 1""",
            (scope_key,),
        ).fetchone()

    def approve(self, decision_id, evidence_id, reviewer, expires_at):
        if not decision_id.strip():
            raise ValueError("La decisión requiere un identificador")
        now = self.clock()
        with closing(self.connect()) as db, db:
            db.execute("BEGIN IMMEDIATE")
            record = db.execute(
                """SELECT e.evidence, v.criteria FROM evaluations e
                   JOIN model_versions v ON e.version = v.version WHERE e.id = ?""", (evidence_id,)
            ).fetchone()
            if record is None:
                raise ValueError("La evaluación no está registrada")
            evidence = parse_evidence(record["evidence"])
            reviewer.require("model:approve", evidence.site_id)
            criteria_data = record["criteria"]
            criteria = ReviewCriteria(**json.loads(criteria_data))
            expiry = timestamp(expires_at)
            retry = db.execute(
                "SELECT evaluation_id, actor, expires_at, criteria FROM approvals WHERE decision_id = ?",
                (decision_id,),
            ).fetchone()
            if retry is not None:
                if tuple(retry) != (evidence_id, reviewer.reviewer_id, expiry, criteria_data):
                    raise ValueError("El identificador ya corresponde a otra decisión")
                return
            ModelApproval(evidence, criteria, reviewer.reviewer_id, now, expires_at)
            key = scope(evidence)
            latest = self._latest(db, key)
            current = timestamp(now)
            if latest is not None and latest["expires_at"] > current and (
                latest["revoked_at"] is None or latest["revoked_at"] > current
            ):
                raise ValueError("Ya hay una aprobación vigente para este alcance")
            db.execute(
                """INSERT INTO approvals
                   (decision_id, scope, evaluation_id, actor, reviewed_at, expires_at, criteria)
                   VALUES (?, ?, ?, ?, ?, ?, ?)""",
                (decision_id, key, evidence_id, reviewer.reviewer_id, current, expiry, criteria_data),
            )

    def revoke(self, decision_id, reviewer, reason):
        if not reason.strip():
            raise ValueError("La revocación requiere un motivo")
        with closing(self.connect()) as db, db:
            db.execute("BEGIN IMMEDIATE")
            entry = db.execute(
                """SELECT a.reviewed_at, e.evidence FROM approvals a
                   JOIN evaluations e ON e.id = a.evaluation_id WHERE a.decision_id = ?""",
                (decision_id,),
            ).fetchone()
            if entry is None:
                raise ValueError("La aprobación no existe")
            reviewer.require("model:revoke", parse_evidence(entry["evidence"]).site_id)
            existing = db.execute("SELECT actor, reason FROM revocations WHERE decision_id = ?", (decision_id,)).fetchone()
            if existing is not None:
                if tuple(existing) != (reviewer.reviewer_id, reason):
                    raise ValueError("La decisión ya fue revocada")
                return
            now = timestamp(self.clock())
            if now < entry["reviewed_at"]:
                raise ValueError("La revocación precede a la decisión")
            db.execute("INSERT INTO revocations VALUES (?, ?, ?, ?)",
                       (decision_id, reviewer.reviewer_id, now, reason))

    def find_approval(self, forecast):
        with closing(self.connect()) as db:
            row = self._latest(db, scope(forecast))
        if row is None:
            return None
        return ModelApproval(
            parse_evidence(row["evidence"]), ReviewCriteria(**json.loads(row["criteria"])), row["actor"],
            datetime.fromisoformat(row["reviewed_at"]), datetime.fromisoformat(row["expires_at"]),
            datetime.fromisoformat(row["revoked_at"]) if row["revoked_at"] else None,
        )

    def history(self, version, reviewer):
        """Return scoped approval and revocation decisions for authorized audit readers."""
        if "model:audit" not in reviewer.permissions or not reviewer.reviewer_id.strip():
            raise PermissionError("Sin permiso de auditoría")
        with closing(self.connect()) as db:
            decisions = db.execute(
                """SELECT a.decision_id, a.actor, a.reviewed_at, a.expires_at, a.evaluation_id,
                          e.evidence, r.actor AS revoked_by, r.recorded_at AS revoked_at, r.reason
                   FROM approvals a JOIN evaluations e ON a.evaluation_id = e.id
                   LEFT JOIN revocations r ON a.decision_id = r.decision_id
                   WHERE e.version = ? ORDER BY a.seq""",
                (version,),
            )
            history = []
            for row in decisions:
                details = dict(row)
                evidence = parse_evidence(details.pop("evidence"))
                if evidence.site_id in reviewer.site_ids:
                    history.append({**details, "site_id": evidence.site_id, "horizon": evidence.horizon})
        return history
