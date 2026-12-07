-- Pruebas de integración del candidato. Solo en Supabase local desechable.
-- Ejecutar con psql -v ON_ERROR_STOP=1 después de aplicar el candidato.
-- Crea datos sintéticos y revierte todo al terminar; no usa datos reales.
begin;
create temporary table fixture (k text primary key, id bigint not null);
grant select on fixture to authenticated, anon;
insert into auth.users (id,email,raw_user_meta_data)
values ('ac000000-0000-4000-8000-000000000001','sal-test-a@example.invalid','{"nombre":"Operador sintético A"}'),
       ('ac000000-0000-4000-8000-000000000002','sal-test-b@example.invalid','{"nombre":"Operador sintético B"}');
update public.perfiles set rol='Personal de salud' where id in
 ('ac000000-0000-4000-8000-000000000001','ac000000-0000-4000-8000-000000000002');
with x as (insert into public.vacunas(nombre) values ('TEST SAL - no clínico') returning id)
 insert into fixture select 'vacuna',id from x;
with x as (insert into public.centros(nombre,direccion,horario,lat,lng)
 values ('TEST SAL sede A','Sintética','Prueba',0,0) returning id)
 insert into fixture select 'a',id from x;
with x as (insert into public.centros(nombre,direccion,horario,lat,lng)
 values ('TEST SAL sede B','Sintética','Prueba',0,0) returning id)
 insert into fixture select 'b',id from x;
insert into operaciones_privadas.personal_sede
 select 'ac000000-0000-4000-8000-000000000001'::uuid,id from fixture where k='a'
 union all
 select 'ac000000-0000-4000-8000-000000000002'::uuid,id from fixture where k='b';
with x as (insert into public.pacientes(nombres,apellidos,documento,fecha_nacimiento,sexo)
 values ('Paciente','Sintético','TEST-SAL-001','1990-01-01','Otro') returning id)
 insert into fixture select 'paciente',id from x;
with x as (insert into public.campanas(nombre,vacuna_id,poblacion_objetivo,centro_id,estado,fecha_inicio,fecha_fin,meta)
 values ('TEST SAL campaña', (select id from fixture where k='vacuna'),'Prueba',
 (select id from fixture where k='a'),'Activa',current_date-2,current_date+2,20) returning id)
 insert into fixture select 'campana',id from x;
with x as (insert into public.lotes(codigo,vacuna_id,centro_id,cantidad,vence,estado_operativo,habilitado_por,habilitado_en)
 select 'TEST-SAL-'||f.k,(select id from fixture where k='vacuna'),f.id,1,current_date+10,'Habilitado',
 'ac000000-0000-4000-8000-000000000001',now() from fixture f where f.k in ('a','b')
 returning id,codigo)
 insert into fixture select codigo,id from x;
with x as (insert into public.lotes(codigo,vacuna_id,centro_id,cantidad,vence,estado_operativo)
 values ('TEST-SAL-ret',(select id from fixture where k='vacuna'),(select id from fixture where k='a'),5,current_date+1,'Retenido') returning id)
 insert into fixture select 'retenido',id from x;
with x as (insert into public.lotes(codigo,vacuna_id,centro_id,cantidad,vence,estado_operativo,habilitado_por,habilitado_en)
 values ('TEST-SAL-tie',(select id from fixture where k='vacuna'),(select id from fixture where k='a'),1,current_date+10,'Habilitado',
 'ac000000-0000-4000-8000-000000000001',now()) returning id)
 insert into fixture select 'empate',id from x;

-- Trigger temporal de fallo controlado: verifica rollback después de descontar.
create function pg_temp.fallo_movimiento() returns trigger language plpgsql as $$
begin
 if new.lote_id=(select id from pg_temp.fixture where k='empate') then
   raise exception 'FALLO_SINTETICO_MOVIMIENTO';
 end if;
 return new;
end $$;
create trigger prueba_rollback_sal before insert on public.movimientos
 for each row execute function pg_temp.fallo_movimiento();

set local role authenticated;
select set_config('request.jwt.claim.sub','ac000000-0000-4000-8000-000000000001',true);
do $$
declare
 a bigint := (select id from fixture where k='a');
 b bigint := (select id from fixture where k='b');
 p bigint := (select id from fixture where k='paciente');
 c bigint := (select id from fixture where k='campana');
 l bigint := (select id from fixture where k='TEST-SAL-a');
 otro bigint := (select id from fixture where k='TEST-SAL-b');
 ret bigint := (select id from fixture where k='retenido');
 empate bigint := (select id from fixture where k='empate');
 v bigint := (select id from fixture where k='vacuna');
 d date := (now() at time zone 'America/La_Paz')::date;
 att uuid := 'ac100000-0000-4000-8000-000000000001';
 att2 uuid := 'ac100000-0000-4000-8000-000000000002';
 key1 uuid := 'ac200000-0000-4000-8000-000000000001';
 key2 uuid := 'ac200000-0000-4000-8000-000000000002';
 r1 jsonb; r2 jsonb; orden bigint[];
begin
 select array_agg(id order by vence,id) into orden from public.lotes_fefo_operativos(a,v);
 if orden is distinct from array[l,empate] then raise exception 'CP-S06 FEFO incorrecto: %',orden; end if;
 if exists(select 1 from public.lotes where id=otro) then raise exception 'CP-S09 acceso cruzado'; end if;
 begin
   perform public.abrir_atencion_operativa(att,p,b);
   raise exception 'CP-S09 sede ajena aceptada';
 exception when insufficient_privilege then null; end;
 perform public.abrir_atencion_operativa(att,p,a);
 begin
   perform public.registrar_vacunacion_operativa(key1,att,c,otro,'Dosis 1',d);
   raise exception 'CP-S05 lote ajeno aceptado';
 exception when raise_exception then
   if sqlerrm <> 'Lote no utilizable en esta operación' then raise; end if;
 end;
 begin
   perform public.registrar_vacunacion_operativa(key1,att,c,ret,'Dosis 1',d);
   raise exception 'CP-S05 retenido aceptado';
 exception when raise_exception then
   if sqlerrm <> 'Lote no utilizable en esta operación' then raise; end if;
 end;
 r1 := public.registrar_vacunacion_operativa(key1,att,c,l,'Dosis 1',d);
 r2 := public.registrar_vacunacion_operativa(key1,att,c,l,'Dosis 1',d);
 if r1 is distinct from r2 or (r1->>'saldo_confirmado')::int <> 0 then
   raise exception 'CP-S04 respuesta no idempotente'; end if;
 begin
   perform public.registrar_vacunacion_operativa(key1,att,c,l,'Dosis 2',d);
   raise exception 'CP-S04 payload distinto aceptado';
 exception when unique_violation then null; end;
 perform public.abrir_atencion_operativa(att2,p,a);
 begin
   perform public.registrar_vacunacion_operativa(key2,att2,c,l,'Dosis 1',d);
   raise exception 'CP-S05 agotado aceptado';
 exception when raise_exception then
   if sqlerrm <> 'Lote no utilizable en esta operación' then raise; end if;
 end;
 begin
   perform public.registrar_vacunacion_operativa(key2,att2,c,empate,'Dosis 1',d);
   raise exception 'CP-S02 fallo inducido no ocurrió';
 exception when raise_exception then
   if sqlerrm <> 'FALLO_SINTETICO_MOVIMIENTO' then raise; end if;
 end;
 begin
   update public.lotes set cantidad=99 where id=l;
   raise exception 'CP-S09 mutación directa permitida';
 exception when insufficient_privilege then null; end;
 raise notice 'Casos secuenciales: validaciones y reintento correctos; falta concurrencia real';
end $$;
reset role;

do $$
declare l bigint := (select id from fixture where k='TEST-SAL-a');
 e bigint := (select id from fixture where k='empate');
 c bigint := (select id from fixture where k='campana');
begin
 if (select cantidad from public.lotes where id=l) <> 0
   or (select cantidad from public.lotes where id=e) <> 1
   or (select aplicadas from public.campanas where id=c) <> 1
   or (select count(*) from public.vacunaciones where campana_id=c) <> 1
   or (select count(*) from public.movimientos where lote_id=l and vacunacion_id is not null) <> 1
   or exists(select 1 from public.movimientos where lote_id=e)
   or (select estado from operaciones_privadas.atenciones where id='ac100000-0000-4000-8000-000000000001') <> 'Vacunada'
   or (select estado from operaciones_privadas.atenciones where id='ac100000-0000-4000-8000-000000000002') <> 'En atención'
 then raise exception 'CP-S01/02/04 invariantes incumplidas'; end if;
 raise notice 'CP-S01/02/04 invariantes de base correctas';
end $$;
rollback;
