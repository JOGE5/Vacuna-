#!/usr/bin/env python3
"""Check the read-only aggregate after the authenticated local RPC smoke test."""

import csv
import io
import os
from pathlib import Path
import subprocess


ROOT = Path(__file__).resolve().parents[3]
QUERY = ROOT / "docs/predictive-engine/sql/aplicaciones_confirmadas_sede.sql"
PORT = int(os.environ.get("VACUNAPLUS_TEST_DB_PORT", "54322"))
DB = f"postgresql://postgres:postgres@127.0.0.1:{PORT}/postgres"
PSQL = ["psql", "-X", "-q", "-v", "ON_ERROR_STOP=1", DB]


def select(statement):
    return subprocess.run(
        [*PSQL, "-At", "-c", statement], check=True, capture_output=True, text=True
    ).stdout.strip()


def main():
    site, vaccine = select("""
        SELECT centro_id, vacuna_id FROM public.campanas
        WHERE nombre = 'TEST PILOTO - CAMPAÑA'
    """).split("|")
    first_day, last_day = select("""
        SELECT day - 1, day + 1
        FROM (SELECT (now() AT TIME ZONE 'America/La_Paz')::date AS day) bounds
    """).split("|")
    result = subprocess.run(
        [*PSQL, "--csv", "-v", f"first_day={first_day}", "-v", f"last_day={last_day}",
         "-f", QUERY],
        check=True, capture_output=True, text=True,
    )
    rows = csv.DictReader(io.StringIO(result.stdout))
    assert rows.fieldnames == [
        "local_date", "site_id", "vaccine_id", "applied_doses",
        "last_event_recorded_at", "extract_started_at", "quality_status",
    ], rows.fieldnames
    matching = [row for row in rows if (row["site_id"], row["vaccine_id"]) == (site, vaccine)]
    assert len(matching) == 1 and matching[0]["applied_doses"] == "1", matching
    assert matching[0]["quality_status"] == "partial", matching

    assert select("""
        SELECT bool_and(NOT has_table_privilege(client, table_name, privilege))
        FROM unnest(ARRAY['anon', 'authenticated']) AS roles(client)
        CROSS JOIN unnest(ARRAY[
            'operaciones_privadas.operaciones_vacunacion',
            'operaciones_privadas.paciente_sede'
        ]) AS tables(table_name)
        CROSS JOIN unnest(ARRAY['SELECT', 'INSERT', 'UPDATE', 'DELETE']) AS access(privilege)
    """) == "t", "Los roles cliente tienen acceso a las tablas privadas"
    assert select("""
        SELECT bool_and(NOT has_table_privilege('authenticated', table_name, privilege))
        FROM unnest(ARRAY[
            'public.campanas', 'public.pacientes', 'public.lotes',
            'public.vacunaciones', 'public.movimientos'
        ]) AS tables(table_name)
        CROSS JOIN unnest(ARRAY['INSERT', 'UPDATE', 'DELETE']) AS access(privilege)
    """) == "t", "Una mutación directa podría eludir los RPC operativos"

    print("Agregado verificado: una dosis canónica tras el reintento, calidad parcial y controles de acceso.")


if __name__ == "__main__":
    main()
