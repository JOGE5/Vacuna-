#!/usr/bin/env python3
"""CP-S03: dos conexiones PostgreSQL reales, solo en BD Supabase local desechable.
Requiere psql. Ejecutar tras esquema inicial y candidato. Deja fixtures TEST para
inspección; eliminar únicamente recreando la BD local de prueba. No usar datos reales.
"""
import concurrent.futures
import os
import subprocess
import uuid

PORT = int(os.environ.get("VACUNAPLUS_TEST_DB_PORT", "54322"))
DB = f"postgresql://postgres:postgres@127.0.0.1:{PORT}/postgres"

def sql(statement, check=True):
    return subprocess.run(
        ["psql", "-X", "-qAt", "-v", "ON_ERROR_STOP=1", DB, "-c", statement],
        capture_output=True, text=True, check=check,
    )

tag = uuid.uuid4().hex[:16]
actor = str(uuid.uuid4())
att1, att2, key1, key2 = (str(uuid.uuid4()) for _ in range(4))
# Únicamente identificadores y textos sintéticos generados localmente.
setup = f"""
begin;
insert into auth.users(id,email,raw_user_meta_data)
values ('{actor}','concurrency-{tag}@example.invalid','{{"nombre":"Operador sintético"}}');
update public.perfiles set rol='Personal de salud' where id='{actor}';
insert into public.vacunas(nombre) values ('TEST CONC {tag}');
insert into public.centros(nombre,direccion,horario,lat,lng)
values ('TEST CONC {tag}','Sintética','Prueba',0,0);
insert into operaciones_privadas.personal_sede
select '{actor}',id from public.centros where nombre='TEST CONC {tag}';
insert into public.pacientes(nombres,apellidos,documento,fecha_nacimiento,sexo)
values ('Paciente','Prueba A','TA-{tag}','1990-01-01','Otro'),
       ('Paciente','Prueba B','TB-{tag}','1990-01-01','Otro');
insert into operaciones_privadas.paciente_sede(paciente_id,centro_id)
select p.id,c.id from public.pacientes p,public.centros c
where p.documento in ('TA-{tag}','TB-{tag}') and c.nombre='TEST CONC {tag}';
insert into public.campanas(nombre,vacuna_id,poblacion_objetivo,centro_id,estado,fecha_inicio,fecha_fin,meta)
select 'TEST CONC {tag}',v.id,'Prueba',c.id,'Activa',current_date-2,current_date+2,10
from public.vacunas v,public.centros c
where v.nombre='TEST CONC {tag}' and c.nombre='TEST CONC {tag}';
insert into operaciones_privadas.productos(vacuna_id,nombre_comercial,fabricante,presentacion,fuente,estado,revisor_id,revisado_en)
select id,'TEST CONC {tag}','TEST','TEST','TEST','Aprobado','{actor}',now()
from public.vacunas where nombre='TEST CONC {tag}';
insert into public.lotes(codigo,vacuna_id,centro_id,cantidad,vence,estado_operativo,habilitado_por,habilitado_en,producto_id)
select 'TEST-CONC-{tag}',v.id,c.id,1,current_date+10,'Habilitado','{actor}',now(),p.id
from public.vacunas v,public.centros c,operaciones_privadas.productos p
where v.nombre='TEST CONC {tag}' and c.nombre='TEST CONC {tag}' and p.vacuna_id=v.id;
insert into operaciones_privadas.atenciones(id,paciente_id,centro_id,actor_id)
select '{att1}',p.id,c.id,'{actor}' from public.pacientes p,public.centros c
where p.documento='TA-{tag}' and c.nombre='TEST CONC {tag}';
insert into operaciones_privadas.atenciones(id,paciente_id,centro_id,actor_id)
select '{att2}',p.id,c.id,'{actor}' from public.pacientes p,public.centros c
where p.documento='TB-{tag}' and c.nombre='TEST CONC {tag}';
commit;
"""
sql(setup)
campaign = int(sql(f"select id from public.campanas where nombre='TEST CONC {tag}'").stdout.strip())
lot = int(sql(f"select id from public.lotes where codigo='TEST-CONC-{tag}'").stdout.strip())

def submit(attention, key):
    return sql(f"""
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','{actor}',true);
select public.registrar_vacunacion_operativa(
 '{key}','{attention}',{campaign},{lot},'Dosis 1',
 (now() at time zone 'America/La_Paz')::date);
select pg_sleep(1);
commit;
""", check=False)

with concurrent.futures.ThreadPoolExecutor(max_workers=2) as executor:
    first = executor.submit(submit, att1, key1)
    second = executor.submit(submit, att2, key2)
    results = [first.result(), second.result()]
successes = [r for r in results if r.returncode == 0]
failures = [r for r in results if r.returncode != 0]
assert len(successes) == 1 and len(failures) == 1, [r.stderr for r in results]
assert "Lote no utilizable" in failures[0].stderr, failures[0].stderr
observed = sql(f"""
select concat_ws('|',
 (select cantidad from public.lotes where id={lot}),
 (select count(*) from public.vacunaciones where campana_id={campaign}),
 (select count(*) from public.movimientos where lote_id={lot}),
 (select aplicadas from public.campanas where id={campaign}),
 (select count(*) from operaciones_privadas.atenciones where id in ('{att1}','{att2}') and estado='Vacunada')
);
""").stdout.strip()
assert observed == "0|1|1|1|1", observed
print("CP-S03 aprobado: dos conexiones, una confirmación, una salida, saldo cero.")
print("Fixture sintético:", tag)
