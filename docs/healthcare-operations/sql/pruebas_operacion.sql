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
with x as (insert into operaciones_privadas.productos(vacuna_id,nombre_comercial,fabricante,presentacion,fuente,estado,revisor_id,revisado_en)
 values((select id from fixture where fixture.k='vacuna'),'TEST PRODUCTO','Fabricante sintético','Presentación de prueba','TEST no clínico','Aprobado',
 'ac000000-0000-4000-8000-000000000001',now()) returning id)
 insert into fixture select 'producto',id from x;
with x as (insert into public.centros(nombre,direccion,horario,lat,lng,verificado)
 values ('TEST SAL sede A','Sintética','Prueba',0,0,true) returning id)
 insert into fixture select 'a',id from x;
with x as (insert into public.centros(nombre,direccion,horario,lat,lng,verificado)
 values ('TEST SAL sede B','Sintética','Prueba',0,0,true) returning id)
 insert into fixture select 'b',id from x;
insert into operaciones_privadas.personal_sede
 select 'ac000000-0000-4000-8000-000000000001'::uuid,id from fixture where fixture.k='a'
 union all
 select 'ac000000-0000-4000-8000-000000000002'::uuid,id from fixture where fixture.k='b';
with x as (insert into public.pacientes(nombres,apellidos,documento,fecha_nacimiento,sexo)
 values ('Paciente','Sintético','TEST-SAL-001','1990-01-01','Otro') returning id)
 insert into fixture select 'paciente',id from x;
insert into operaciones_privadas.paciente_sede
 values((select id from fixture where fixture.k='paciente'),(select id from fixture where fixture.k='a'));
with x as (insert into public.campanas(nombre,vacuna_id,poblacion_objetivo,centro_id,estado,fecha_inicio,fecha_fin,meta)
 values ('TEST SAL campaña', (select id from fixture where fixture.k='vacuna'),'Prueba',
 (select id from fixture where fixture.k='a'),'Activa',current_date-2,current_date+2,20) returning id)
 insert into fixture select 'campana',id from x;
with x as (insert into public.lotes(codigo,vacuna_id,centro_id,cantidad,vence,estado_operativo,habilitado_por,habilitado_en,producto_id)
 select 'TEST-SAL-'||f.k,(select id from fixture where fixture.k='vacuna'),f.id,1,current_date+10,'Habilitado',
 'ac000000-0000-4000-8000-000000000001',now(),(select id from fixture where fixture.k='producto') from fixture f where f.k in ('a','b')
 returning id,codigo)
 insert into fixture select codigo,id from x;
with x as (insert into public.lotes(codigo,vacuna_id,centro_id,cantidad,vence,estado_operativo)
 values ('TEST-SAL-ret',(select id from fixture where fixture.k='vacuna'),(select id from fixture where fixture.k='a'),5,current_date+1,'Retenido') returning id)
 insert into fixture select 'retenido',id from x;
with x as (insert into public.lotes(codigo,vacuna_id,centro_id,cantidad,vence,estado_operativo,habilitado_por,habilitado_en,producto_id)
 values ('TEST-SAL-tie',(select id from fixture where fixture.k='vacuna'),(select id from fixture where fixture.k='a'),1,current_date+10,'Habilitado',
 'ac000000-0000-4000-8000-000000000001',now(),(select id from fixture where fixture.k='producto')) returning id)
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
 a bigint := (select id from fixture where fixture.k='a');
 b bigint := (select id from fixture where fixture.k='b');
 p bigint := (select id from fixture where fixture.k='paciente');
 c bigint := (select id from fixture where fixture.k='campana');
 l bigint := (select id from fixture where fixture.k='TEST-SAL-a');
 otro bigint := (select id from fixture where fixture.k='TEST-SAL-b');
 ret bigint := (select id from fixture where fixture.k='retenido');
 empate bigint := (select id from fixture where fixture.k='empate');
 v bigint := (select id from fixture where fixture.k='vacuna');
 d date := (now() at time zone 'America/La_Paz')::date;
 att uuid := 'ac100000-0000-4000-8000-000000000001';
 att2 uuid := 'ac100000-0000-4000-8000-000000000002';
 key1 uuid := 'ac200000-0000-4000-8000-000000000001';
 key2 uuid := 'ac200000-0000-4000-8000-000000000002';
 r1 jsonb; r2 jsonb; orden bigint[];
begin
 select array_agg(id order by vence,id) into orden from public.lotes_fefo_operativos(a,v);
 if orden is distinct from array[l,empate] then raise exception 'CP-S06 FEFO incorrecto: %',orden; end if;
 select array_agg(id order by vence,id) into orden from public.sal_lotes_producto(a,(select id from fixture where fixture.k='producto'));
 if orden is distinct from array[l,empate] then raise exception 'CP-S06 FEFO por presentación incorrecto'; end if;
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
declare l bigint := (select id from fixture where fixture.k='TEST-SAL-a');
 e bigint := (select id from fixture where fixture.k='empate');
 c bigint := (select id from fixture where fixture.k='campana');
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
-- Piloto de interfaz: borrador persistente, recuperación, confirmación y reconocimiento.
drop trigger prueba_rollback_sal on public.movimientos;
set local role authenticated;
select set_config('request.jwt.claim.sub','ac000000-0000-4000-8000-000000000001',true);
do $$
declare
 a bigint := (select id from fixture where fixture.k='a');
 p bigint := (select id from fixture where fixture.k='paciente');
 c bigint := (select id from fixture where fixture.k='campana');
 l bigint := (select id from fixture where fixture.k='empate');
 k uuid := 'ac300000-0000-4000-8000-000000000001';
 d jsonb; r jsonb;
begin
 if jsonb_array_length(public.sal_piloto_contexto()) <> 1 then
   raise exception 'Piloto: campañas no filtradas';
 end if;
 if (public.sal_piloto_contexto('TEST-SAL-001',a)->>'paciente_id')::bigint is distinct from p then
   raise exception 'Piloto: búsqueda exacta incorrecta';
 end if;
 d := public.sal_piloto_borrador('preparar',k,p,c,l,'Dosis 2');
 if d->>'estado' <> 'pendiente' or (select cantidad from public.lotes where id=l) <> 1 then
   raise exception 'Piloto: preparar alteró stock o estado';
 end if;
 if public.sal_piloto_borrador('consultar') is distinct from d then
   raise exception 'Piloto: recuperación de borrador fallida';
 end if;
end $$;
select set_config('request.jwt.claim.sub','ac000000-0000-4000-8000-000000000002',true);
do $$
begin
 if public.sal_piloto_borrador('consultar') is not null then raise exception 'Piloto: acceso ajeno'; end if;
 if exists(select 1 from public.pacientes where id=(select id from fixture where fixture.k='paciente'))
    or public.sal_piloto_contexto('TEST-SAL-001',(select id from fixture where fixture.k='b')) is not null then
   raise exception 'CP-S09 paciente de otra sede visible';
 end if;
 begin
   perform public.sal_piloto_borrador('confirmar','ac300000-0000-4000-8000-000000000001');
   raise exception 'Piloto: confirmación ajena aceptada';
 exception when raise_exception then
   if sqlerrm <> 'Operación no encontrada' then raise; end if;
 end;
end $$;
select set_config('request.jwt.claim.sub','ac000000-0000-4000-8000-000000000001',true);
do $$
declare k uuid:='ac300000-0000-4000-8000-000000000001'; r jsonb;
begin
 r:=public.sal_piloto_borrador('confirmar',k);
 if r->>'estado'<>'confirmado'
    or r is distinct from public.sal_piloto_borrador('confirmar',k)
    or r is distinct from public.sal_piloto_borrador('consultar') then
   raise exception 'Piloto: confirmación/recuperación incorrecta';
 end if;
 perform public.sal_piloto_borrador('reconocer',k);
 if public.sal_piloto_borrador('consultar') is not null then
   raise exception 'Piloto: reconocimiento incorrecto';
 end if;
 raise notice 'PILOTO: recuperación, confirmación idempotente y aislamiento correctos';
end $$;
reset role;
do $$
declare l bigint := (select id from fixture where fixture.k='empate');
begin
 if (select cantidad from public.lotes where id=l) <> 0
    or (select count(*) from public.movimientos where lote_id=l) <> 1 then
   raise exception 'Piloto: doble descuento o movimiento';
 end if;
end $$;
-- SAL-05/06: catálogo ficticio y reposición externa parcial.
select set_config('request.jwt.claim.sub','',true);
insert into operaciones_privadas.protocolos(producto_id,version,titulo,fuente,fecha_documento,estado,revisor_id,revisado_en)
 values((select id from fixture where fixture.k='producto'),'TEST-v1','TEST documento de prueba','TEST no clínico',current_date,'Aprobado','ac000000-0000-4000-8000-000000000001',now()),
 ((select id from fixture where fixture.k='producto'),'TEST-v2','TEST borrador oculto','TEST no clínico',current_date,'Borrador',null,null);
update public.perfiles set rol='Coordinador' where id='ac000000-0000-4000-8000-000000000002';
insert into operaciones_privadas.personal_sede values('ac000000-0000-4000-8000-000000000002',(select id from fixture where fixture.k='a'));
set local role authenticated;
select set_config('request.jwt.claims','{"aal":"aal2"}',true);
select set_config('request.jwt.claim.sub','ac000000-0000-4000-8000-000000000001',true);
do $$
declare k uuid:='ac400000-0000-4000-8000-000000000001';
 a bigint:=(select id from fixture where fixture.k='a');
 v bigint:=(select id from fixture where fixture.k='vacuna');
 p bigint:=(select id from fixture where fixture.k='producto');
 r jsonb;
begin
 r:=public.sal_protocolos(a,v);
 if jsonb_array_length(r)<>1 or r->0->>'version'<>'TEST-v1' then
   raise exception 'CP-S12 protocolo borrador visible';
 end if;
 r:=public.sal_reposicion('solicitar',k,jsonb_build_object('centro_id',a,'producto_id',p,'cantidad',10));
 if r->>'estado'<>'Solicitada' then raise exception 'Solicitud no registrada'; end if;
 begin
   perform public.sal_reposicion('aprobar',k,'{"cantidad":8,"motivo":"Prueba sintética"}');
   raise exception 'Aprobación no autorizada';
 exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','ac000000-0000-4000-8000-000000000002',true);
do $$
declare k uuid:='ac400000-0000-4000-8000-000000000001';
begin
 perform public.sal_reposicion('aprobar',k,'{"cantidad":8,"motivo":"Prueba sintética"}');
 perform public.sal_reposicion('despachar',k,'{"cantidad":7,"referencia_externa":"TEST-DESPACHO"}');
end $$;
select set_config('request.jwt.claim.sub','ac000000-0000-4000-8000-000000000001',true);
do $$
declare k uuid:='ac400000-0000-4000-8000-000000000001';
 l bigint:=(select id from fixture where fixture.k='empate');
 datos jsonb:=jsonb_build_object('recepcion_id','ac410000-0000-4000-8000-000000000001','lote_id',l,
  'aceptadas',2,'retenidas',1,'rechazadas',1,'motivo','TEST diferencia');
 r jsonb;
begin
 r:=public.sal_reposicion('recibir',k,datos);
 if r->>'estado'<>'Parcial' or (r->>'recibidas')::int<>4
    or r is distinct from public.sal_reposicion('recibir',k,datos)
    or (select cantidad from public.lotes where id=l)<>2 then
   raise exception 'CP-S07 parcial o idempotencia incorrecta';
 end if;
 begin
   perform public.sal_reposicion('recibir',k,jsonb_build_object('recepcion_id','ac410000-0000-4000-8000-000000000002',
    'lote_id',l,'aceptadas',4,'retenidas',0,'rechazadas',0));
   raise exception 'CP-S08 sobre recepción aceptada';
 exception when raise_exception then
   if sqlerrm<>'Recepción excede despacho' then raise; end if;
 end;
 r:=public.sal_reposicion('recibir',k,jsonb_build_object('recepcion_id','ac410000-0000-4000-8000-000000000002',
    'lote_id',l,'aceptadas',3,'retenidas',0,'rechazadas',0));
 if r->>'estado'<>'Recibida' or (select cantidad from public.lotes where id=l)<>5 then
   raise exception 'CP-S07 recepción total incorrecta';
 end if;
 raise notice 'SAL-05/06: CP-S07/08/12 recepción y protocolos sintéticos correctos';
end $$;
reset role;
do $$
declare l bigint:=(select id from fixture where fixture.k='empate');
begin
 if (select sum(cantidad) from public.movimientos where lote_id=l and tipo='Entrada')<>5
   or (select count(*) from public.movimientos where lote_id=l and recepcion_id is not null)<>2 then
   raise exception 'Auditoría de recepción incorrecta';
 end if;
end $$;
-- Panel y referencia estable: misma solicitud no duplica, payload distinto falla.
set local role authenticated;
select set_config('request.jwt.claim.sub','ac000000-0000-4000-8000-000000000001',true);
do $$
declare a bigint:=(select id from fixture where fixture.k='a');
 p bigint:=(select id from fixture where fixture.k='producto');
 x jsonb; y jsonb; panel jsonb;
begin
 panel:=public.sal_panel_logistico();
 if jsonb_array_length(panel->'sedes')<>1 or jsonb_array_length(panel->'solicitudes')<>1 then
 raise exception 'Panel no respeta sede o historial'; end if;
 x:=public.sal_reposicion_referencia('solicitar','TEST-REF-001',null,
 jsonb_build_object('centro_id',a,'producto_id',p,'cantidad',4));
 y:=public.sal_reposicion_referencia('solicitar','TEST-REF-001',null,
 jsonb_build_object('centro_id',a,'producto_id',p,'cantidad',4));
 if x is distinct from y then raise exception 'Referencia no idempotente'; end if;
 begin
 perform public.sal_reposicion_referencia('solicitar','TEST-REF-001',null,
 jsonb_build_object('centro_id',a,'producto_id',p,'cantidad',5));
 raise exception 'Referencia incompatible aceptada';
 exception when unique_violation then null; end;
 raise notice 'PANEL: consulta y referencia estable verificadas';
end $$;
reset role;
-- SAL-12/13: motivo ficticio revisado y corte sin cambios de inventario.
select set_config('request.jwt.claim.sub','',true);
with x as (insert into operaciones_privadas.motivos_no_vacunacion(codigo,version,descripcion,fuente,estado,revisor_id,revisado_en)
 values('TEST','v1','Motivo exclusivamente sintético','TEST no clínico','Aprobado',
 'ac000000-0000-4000-8000-000000000001',now()) returning id)
 insert into fixture select 'motivo',id from x;
set local role authenticated;
select set_config('request.jwt.claim.sub','ac000000-0000-4000-8000-000000000001',true);
do $$
declare a bigint:=(select id from fixture where fixture.k='a');
 p bigint:=(select id from fixture where fixture.k='paciente');
 l bigint:=(select id from fixture where fixture.k='empate');
 m bigint:=(select id from fixture where fixture.k='motivo');
 att uuid:='ac500000-0000-4000-8000-000000000001';
 r jsonb;
begin
 if jsonb_array_length(public.sal_motivos_no_vacunacion(a))<>1 then raise exception 'Motivo no consultable'; end if;
 r:=public.sal_no_vacunacion(att,p,a,m);
 if r->>'estado'<>'No vacunada' or r is distinct from public.sal_no_vacunacion(att,p,a,m)
   or (select cantidad from public.lotes where id=l)<>5 then raise exception 'CP-S10 no vacunación'; end if;
 r:=public.sal_corte_inventario('abrir',l);
 if (r->>'apertura')::int<>5 then raise exception 'CP-S15 apertura incorrecta'; end if;
 begin
   perform public.sal_corte_inventario('cortar',l,4);
   raise exception 'CP-S15 diferencia sin motivo aceptada';
 exception when raise_exception then
   if sqlerrm<>'Documenta la diferencia sin modificar inventario' then raise; end if;
 end;
 r:=public.sal_corte_inventario('cortar',l,4,'TEST diferencia física');
 if r->>'estado'<>'Corte registrado' or (r->>'diferencia_fisica')::int<>-1
  or (r->>'diferencia_registro')::int<>0 or (select cantidad from public.lotes where id=l)<>5
  or r is distinct from public.sal_corte_inventario('cortar',l,4,'TEST diferencia física') then
   raise exception 'CP-S15 conciliación incorrecta'; end if;
 raise notice 'JORNADA: CP-S10/15 no vacunación y corte conciliado sin alterar stock';
end $$;
reset role;
do $$
begin
 if (select estado from operaciones_privadas.atenciones where id='ac500000-0000-4000-8000-000000000001')<>'No vacunada'
 or (select count(*) from operaciones_privadas.no_vacunaciones where atencion_id='ac500000-0000-4000-8000-000000000001')<>1
 or exists(select 1 from public.vacunaciones v join operaciones_privadas.atenciones a on a.vacunacion_id=v.id
 where a.id='ac500000-0000-4000-8000-000000000001') then raise exception 'CP-S10 integridad'; end if;
end $$;
rollback;
