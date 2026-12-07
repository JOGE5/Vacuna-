#!/usr/bin/env python3
"""CP-05 y CP-06 con conexiones PostgreSQL reales y simultáneas.

Uso:
  DB=postgresql://postgres:postgres@127.0.0.1:54322/postgres python3 scripts/citizen/prueba_ultimo_cupo.py
  PSQL="docker exec -i contenedor psql -U postgres -d vp" python3 scripts/citizen/prueba_ultimo_cupo.py

Opciones: --rondas N (20) --clientes N (8)
"""
import argparse
import json
import os
import shlex
import subprocess
import sys
import time
import uuid

LOCK = 424242
NS = uuid.UUID("6b1f3c62-0d6e-4c1a-9a43-3f5d2c9e7a10")


def psql_cmd():
    if os.environ.get("PSQL"):
        return shlex.split(os.environ["PSQL"])
    if os.environ.get("DB"):
        return ["psql", os.environ["DB"]]
    sys.exit("Define DB o PSQL")


def run(sql):
    r = subprocess.run(
        psql_cmd() + ["-X", "-q", "-t", "-A", "-v", "ON_ERROR_STOP=1"],
        input=sql, text=True, capture_output=True,
    )
    if r.returncode != 0:
        sys.exit(f"Error de preparación:\n{r.stderr}")
    return r.stdout.strip()


def usuario(i):
    return str(uuid.uuid5(NS, f"cliente-{i}"))


def preparar(clientes):
    valores = ",".join(f"('{usuario(i)}', 'concurrencia{i}@example.com')" for i in range(clientes))
    run(f"insert into auth.users (id, email) values {valores} on conflict (id) do nothing;")
    return int(run("select id from public.vacunas where nombre = 'COVID-19';"))


def franja_vacia(n):
    fid = run(f"""
      select f.id from ciudadania.franjas f
      join public.centros c on c.id = f.centro_id
      where c.nombre = 'Centro Norte' and f.inicio > now() + interval '2 days'
      order by f.inicio desc offset {n} limit 1;""")
    run(f"""
      delete from ciudadania.citas where franja_id = {fid};
      update ciudadania.franjas set capacidad = 1, reservadas = 0, estado = 'activa'
      where id = {fid};""")
    return int(fid)


def limpiar_usuarios(clientes):
    ids = ",".join(f"'{usuario(i)}'" for i in range(clientes))
    run(f"delete from ciudadania.citas where ciudadano_id in ({ids});")


def cliente(uid, franja, vacuna, clave, documento):
    sql = f"""
select pg_advisory_lock_shared({LOCK});
select pg_advisory_unlock_shared({LOCK});
set role authenticated;
select set_config('request.jwt.claim.sub', '{uid}', false);
select public.cit_reservar({franja}, {vacuna}, 'Persona Prueba', '{documento}', '{clave}');
"""
    return subprocess.Popen(
        psql_cmd() + ["-X", "-q", "-t", "-A"],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
    ), sql


def esperar_bloqueados(n, limite=20):
    fin = time.time() + limite
    while time.time() < fin:
        espera = int(run(f"""
          select count(*) from pg_locks
          where locktype = 'advisory' and objid = {LOCK} and not granted;"""))
        if espera >= n:
            return
        time.sleep(0.1)
    sys.exit(f"Solo {espera} de {n} clientes llegaron a la barrera")


def carrera(franja, vacuna, participantes):
    coordinador = subprocess.Popen(
        psql_cmd() + ["-X", "-q", "-t", "-A"],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
    )
    coordinador.stdin.write(f"select pg_advisory_lock({LOCK});\nselect 'listo';\n")
    coordinador.stdin.flush()
    coordinador.stdout.readline()
    coordinador.stdout.readline()

    procesos = []
    for uid, clave, doc in participantes:
        p, sql = cliente(uid, franja, vacuna, clave, doc)
        p.stdin.write(sql)
        p.stdin.close()
        procesos.append(p)
    esperar_bloqueados(len(procesos))

    coordinador.stdin.write(f"select pg_advisory_unlock({LOCK});\n\\q\n")
    coordinador.stdin.flush()
    coordinador.wait(timeout=20)

    resultados = []
    for p in procesos:
        out, err = p.communicate(timeout=30)
        cita = None
        for linea in out.splitlines():
            if linea.startswith("{"):
                cita = json.loads(linea)
        resultados.append((cita, err.strip()))
    return resultados


def estado(franja):
    reservadas, citas = run(f"""
      select f.reservadas, (select count(*) from ciudadania.citas c
                            where c.franja_id = f.id and c.estado = 'confirmada')
      from ciudadania.franjas f where f.id = {franja};""").split("|")
    return int(reservadas), int(citas)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rondas", type=int, default=20)
    ap.add_argument("--clientes", type=int, default=8)
    a = ap.parse_args()
    vacuna = preparar(a.clientes)
    fallos = 0

    print(f"CP-05: {a.rondas} rondas, {a.clientes} conexiones por el último cupo")
    total_ok = total_sin_cupo = 0
    for r in range(a.rondas):
        limpiar_usuarios(a.clientes)
        franja = franja_vacia(r)
        participantes = [(usuario(i), str(uuid.uuid4()), f"CI {7000000 + i}") for i in range(a.clientes)]
        res = carrera(franja, vacuna, participantes)
        ok = sum(1 for c, _ in res if c)
        sin_cupo = sum(1 for c, e in res if not c and "No quedan cupos" in e)
        otros = [e for c, e in res if not c and "No quedan cupos" not in e]
        reservadas, citas = estado(franja)
        total_ok += ok
        total_sin_cupo += sin_cupo
        if ok != 1 or reservadas != 1 or citas != 1 or otros:
            fallos += 1
            print(f"  ronda {r + 1}: FALLA confirmadas={ok} reservadas={reservadas} citas={citas} otros={otros}")
    print(f"  confirmadas={total_ok} (esperado {a.rondas}), rechazadas por cupo={total_sin_cupo}"
          f" (esperado {a.rondas * (a.clientes - 1)})")

    print(f"CP-06: {a.rondas} rondas, misma clave enviada por 2 conexiones a la vez")
    for r in range(a.rondas):
        limpiar_usuarios(a.clientes)
        franja = franja_vacia(r)
        clave = str(uuid.uuid4())
        uid = usuario(0)
        res = carrera(franja, vacuna, [(uid, clave, "CI 7100000"), (uid, clave, "CI 7100000")])
        ids = {c["id"] for c, _ in res if c}
        errores = [e for c, e in res if not c]
        reservadas, citas = estado(franja)
        if len(ids) != 1 or errores or reservadas != 1 or citas != 1:
            fallos += 1
            print(f"  ronda {r + 1}: FALLA ids={ids} errores={errores} reservadas={reservadas} citas={citas}")
    limpiar_usuarios(a.clientes)

    if fallos:
        print(f"RESULTADO: {fallos} rondas fallidas")
        sys.exit(1)
    print("RESULTADO: sin duplicados ni sobreasignación en todas las rondas")


if __name__ == "__main__":
    main()
