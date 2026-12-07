#!/usr/bin/env bash
set -euo pipefail
vacunaplus_pg=$(mktemp -d /tmp/vacunaplus-pg.XXXXXXXX)
initdb -D "$vacunaplus_pg/data" -A trust --no-locale > "$vacunaplus_pg/init.log"
pg_ctl -D "$vacunaplus_pg/data" -l "$vacunaplus_pg/server.log" -o "-c listen_addresses='' -k $vacunaplus_pg -p 54945" -w start
trap 'pg_ctl -D "$vacunaplus_pg/data" -m fast -w stop >/dev/null' EXIT
pg=(psql -h "$vacunaplus_pg" -p 54945 -d postgres -v ON_ERROR_STOP=1 -q)
"${pg[@]}" <<'SQL'
create schema auth;
create role anon;
create role authenticated;
create table auth.users (id uuid primary key, email text, raw_user_meta_data jsonb);
create function auth.uid() returns uuid language sql stable as 'select null::uuid';
SQL
"${pg[@]}" -f supabase/migrations/20261012194000_esquema_inicial.sql
"${pg[@]}" <<'SQL'
insert into public.vacunas (nombre) values ('TEST BCG');
insert into public.centros (nombre,direccion,horario,lat,lng)
values ('TEST SEDE A','TEST','TEST',0,0), ('TEST SEDE B','TEST','TEST',0,0);
insert into public.pacientes (nombres,apellidos,documento,fecha_nacimiento,sexo)
values ('TEST','FIXTURE','FIXTURE-01','2000-01-01','Otro');
insert into public.vacunaciones (paciente_id,vacuna_id,dosis,lote_codigo,centro_id,fecha,creado_en)
values
 (1,1,'Dosis 1','TEST',1,'2026-11-01','2026-11-01 23:00Z'),
 (1,1,'Dosis 1','TEST',1,'2026-11-01','2026-11-04 01:00Z'),
 (1,1,'Dosis 1','TEST',1,'2026-11-02','2026-11-02 18:00Z'),
 (1,1,'Dosis 1','TEST',2,'2026-11-02','2026-11-04 01:00Z');
SQL
result=$("${pg[@]}" -At -v first_day=2026-11-01 -v last_day=2026-11-04 \
    -v visible_at=2026-11-03T00:00:00Z -f docs/predictive-engine/sql/cobertura_sede.sql)
printf '%s\n' "$result"
test "$result" = $'1|1|3|2|1|2|2\n2|1|1|0|1|0|4'
printf '%s\n' 'Dos sedes, registros tardíos y días sin reporte comprobados en PostgreSQL.'

if (( $# > 0 )); then
    "${pg[@]}" -f "$1"
    "${pg[@]}" <<'SQL'
insert into auth.users (id,email,raw_user_meta_data)
values ('2af91872-b528-41dc-bbf2-ff599721eed6','fixture@example.test',
        '{"full_name":"Fixture técnica"}');
insert into operaciones_privadas.operaciones_vacunacion
    (actor_id,clave,solicitud,vacunacion_id,respuesta)
select '2af91872-b528-41dc-bbf2-ff599721eed6'::uuid,
       'ed209edf-4c1f-44b8-8c08-7f1eaedb6344'::uuid, '{}'::jsonb, id, '{}'::jsonb
from public.vacunaciones where id = 1;
SQL
    canonical=$("${pg[@]}" -At -v first_day=2026-11-01 -v last_day=2026-11-04 \
        -f docs/predictive-engine/sql/aplicaciones_confirmadas_sede.sql)
    [[ "$canonical" = 2026-11-01\|1\|1\|1\|*\|partial ]]
    [[ "$canonical" != *$'\n'* ]]
    printf '%s\n' 'Una confirmación canónica agregada. Los tres registros de la vía anterior quedan fuera.'
fi
