-- SAL-05/06: candidato local. Requiere los candidatos anteriores.
-- No ejecutar en producción. Catálogo y revisión deben acordarse con responsables.
begin;
create table operaciones_privadas.protocolos (
 id bigint generated always as identity primary key,
 producto_id bigint not null references operaciones_privadas.productos(id),
 version text not null check(btrim(version)<>''),
 titulo text not null check(btrim(titulo)<>''),
 fuente text not null check(btrim(fuente)<>''),
 fecha_documento date not null,
 estado text not null default 'Borrador' check(estado in ('Borrador','Aprobado','Retirado')),
 revisor_id uuid references public.perfiles(id),
 revisado_en timestamptz,
 unique(producto_id,version),
 check(estado<>'Aprobado' or (revisor_id is not null and revisado_en is not null))
);

create table operaciones_privadas.solicitudes_reposicion (
 id uuid primary key,
 centro_id bigint not null references public.centros(id),
 producto_id bigint not null references operaciones_privadas.productos(id),
 solicitante_id uuid not null references public.perfiles(id),
 solicitadas integer not null check(solicitadas>0),
 aprobadas integer check(aprobadas between 0 and solicitadas),
 despachadas integer check(despachadas>0 and despachadas<=aprobadas),
 aprobador_id uuid references public.perfiles(id),
 aprobado_en timestamptz,
 despachador_id uuid references public.perfiles(id),
 despachado_en timestamptz,
 referencia_externa text,
 estado text not null default 'Solicitada' check(estado in ('Solicitada','Rechazada','Aprobada','Despachada','Parcial','Recibida')),
 creado_en timestamptz not null default now(),
 check(estado='Solicitada' or (aprobadas is not null and aprobador_id is not null and aprobado_en is not null)),
 check(estado<>'Rechazada' or aprobadas=0),
 check(estado not in ('Despachada','Parcial','Recibida') or
  (despachadas is not null and despachador_id is not null and despachado_en is not null and btrim(referencia_externa)<>''))
);
alter table operaciones_privadas.solicitudes_reposicion add column motivo_decision text;
create table operaciones_privadas.recepciones (
 id uuid primary key,
 solicitud_id uuid not null references operaciones_privadas.solicitudes_reposicion(id),
 lote_id bigint not null references public.lotes(id),
 receptor_id uuid not null references public.perfiles(id),
 aceptadas integer not null check(aceptadas>=0),
 retenidas integer not null check(retenidas>=0),
 rechazadas integer not null check(rechazadas>=0),
 motivo text not null default '',
 recibido_en timestamptz not null default now(),
 check(aceptadas::bigint+retenidas+rechazadas>0),
 check((retenidas=0 and rechazadas=0) or btrim(motivo)<>'')
);
alter table public.movimientos add column recepcion_id uuid unique references operaciones_privadas.recepciones(id);
alter table operaciones_privadas.protocolos enable row level security;
alter table operaciones_privadas.solicitudes_reposicion enable row level security;
alter table operaciones_privadas.recepciones enable row level security;
revoke all on operaciones_privadas.productos,operaciones_privadas.protocolos,
 operaciones_privadas.solicitudes_reposicion,operaciones_privadas.recepciones from public,anon,authenticated;
create index recepciones_solicitud_idx on operaciones_privadas.recepciones(solicitud_id);

-- Solo referencias documentales aprobadas. No se generan reglas clínicas.
create function operaciones_privadas.consultar_protocolos(p_centro bigint,p_vacuna bigint)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not operaciones_privadas.autorizado(p_centro) then
   raise exception 'Sede no autorizada' using errcode='42501';
 end if;
 return coalesce((select jsonb_agg(jsonb_build_object('producto_id',pr.id,'producto',pr.nombre_comercial,
   'fabricante',pr.fabricante,'presentacion',pr.presentacion,'titulo',p.titulo,'version',p.version,
   'fuente',p.fuente,'fecha_documento',p.fecha_documento,'revisado_en',p.revisado_en) order by pr.id,p.id)
   from operaciones_privadas.productos pr join operaciones_privadas.protocolos p on p.producto_id=pr.id
   where pr.vacuna_id=p_vacuna and pr.estado='Aprobado' and p.estado='Aprobado'),'[]'::jsonb);
end $$;
create function public.sal_protocolos(p_centro bigint,p_vacuna bigint)
returns jsonb language sql stable security invoker set search_path='' as $$
 select operaciones_privadas.consultar_protocolos(p_centro,p_vacuna)
$$;

-- Reposición desde proveedor EXTERNO, no traslado interno entre sedes.
-- Un despacho por solicitud y varias recepciones. Solo las cantidades aceptadas
-- ingresan al lote; las retenidas/rechazadas quedan en el registro de recepción.
-- p_datos es un contrato JSON tipado mediante cast; ningún actor viene del cliente.
-- Depositario de permisos de los dos clientes sobre la misma reposición.
create function operaciones_privadas.puede_reponer(p_accion text,p_centro bigint)
returns boolean language sql stable security definer set search_path='' as $$
  select operaciones_privadas.sede_asignada(p_centro) and exists (
    select 1 from public.perfiles p where p.id = auth.uid() and p.activo and (
      (p_accion = 'consultar' and p.rol in ('Coordinador','Responsable de sede','Personal de salud'))
      or (coalesce(auth.jwt()->>'aal','')='aal2' and (
        (p_accion in ('aprobar','despachar') and p.rol='Coordinador')
        or (p_accion in ('solicitar','recibir') and p.rol in ('Responsable de sede','Personal de salud'))
      ))
    )
  )
$$;
revoke all on function operaciones_privadas.puede_reponer(text,bigint) from public,anon,authenticated;

create function operaciones_privadas.reposicion(p_accion text,p_id uuid,p_datos jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 actor uuid:=auth.uid();
 s operaciones_privadas.solicitudes_reposicion;
 r operaciones_privadas.recepciones;
 l public.lotes;
 c bigint; pr bigint; n integer;
 a integer; t integer; z integer;
 rec uuid; lote bigint; motivo text; ref text;
 acumulado bigint; recibido bigint;
begin
 if actor is null or p_id is null then
   raise exception 'Operación no autorizada' using errcode='42501';
 end if;
 -- Bloqueo por solicitud incluso antes de crearla.
 perform pg_advisory_xact_lock(hashtextextended('sal-reposicion:'||p_id::text,0));
 select * into s from operaciones_privadas.solicitudes_reposicion where id=p_id for update;
 if s.id is not null and not operaciones_privadas.puede_reponer(p_accion,s.centro_id) then
   raise exception 'Sede no autorizada' using errcode='42501';
 end if;
 if p_accion='solicitar' then
   c:=(p_datos->>'centro_id')::bigint;
   pr:=(p_datos->>'producto_id')::bigint;
   n:=(p_datos->>'cantidad')::integer;
   if c is null or not operaciones_privadas.puede_reponer(p_accion,c) then
     raise exception 'Sede no autorizada' using errcode='42501';
   end if;
   if not exists (select 1 from public.centros where id=c and abierto and verificado) then
     raise exception 'Sede no disponible o pendiente de verificación';
   end if;
   if pr is null or n is null or n not between 1 and 1000000 or not exists
     (select 1 from operaciones_privadas.productos where id=pr and estado='Aprobado') then
     raise exception 'Producto no aprobado o cantidad inválida';
   end if;
   if s.id is null then
     insert into operaciones_privadas.solicitudes_reposicion(id,centro_id,producto_id,solicitante_id,solicitadas)
     values(p_id,c,pr,actor,n) returning * into s;
   elsif s.centro_id<>c or s.producto_id<>pr or s.solicitadas<>n or s.solicitante_id<>actor then
     raise exception 'Clave de solicitud en conflicto' using errcode='23505';
   end if;
 elsif s.id is null then
   raise exception 'Solicitud inexistente';
 elsif p_accion='consultar' then
   null;
 elsif p_accion='aprobar' then
   n:=(p_datos->>'cantidad')::integer;
   motivo:=btrim(coalesce(p_datos->>'motivo',''));
   if length(motivo) not between 3 and 250 then raise exception 'Motivo de decisión inválido'; end if;
   if n is null or n<0 or n>s.solicitadas then raise exception 'Cantidad aprobada inválida'; end if;
   if s.estado='Solicitada' then
     update operaciones_privadas.solicitudes_reposicion
     set aprobadas=n,aprobador_id=actor,aprobado_en=now(),motivo_decision=motivo,
       estado=case when n=0 then 'Rechazada' else 'Aprobada' end
     where id=p_id returning * into s;
   elsif s.aprobadas is distinct from n or s.aprobador_id is distinct from actor or s.motivo_decision is distinct from motivo then
     raise exception 'Aprobación ya registrada o incompatible';
   end if;
 elsif p_accion='despachar' then
   n:=(p_datos->>'cantidad')::integer;
   ref:=btrim(coalesce(p_datos->>'referencia_externa',''));
   if n is null or n<=0 or s.aprobadas is null or n>s.aprobadas or ref='' then
     raise exception 'Despacho inválido';
   end if;
   if s.estado='Aprobada' then
     update operaciones_privadas.solicitudes_reposicion
     set despachadas=n,despachador_id=actor,despachado_en=now(),referencia_externa=ref,estado='Despachada'
     where id=p_id returning * into s;
   elsif s.despachadas is distinct from n or s.referencia_externa is distinct from ref
     or s.despachador_id is distinct from actor then
     raise exception 'Despacho ya registrado o incompatible';
   end if;
 elsif p_accion='recibir' then
   rec:=(p_datos->>'recepcion_id')::uuid;
   lote:=(p_datos->>'lote_id')::bigint;
   a:=(p_datos->>'aceptadas')::integer;
   t:=(p_datos->>'retenidas')::integer;
   z:=(p_datos->>'rechazadas')::integer;
   motivo:=btrim(coalesce(p_datos->>'motivo',''));
   if rec is null or lote is null or a is null or t is null or z is null
      or a<0 or t<0 or z<0 or a::bigint+t+z<=0 or ((t>0 or z>0) and motivo='') then
     raise exception 'Recepción inválida';
   end if;
   select * into r from operaciones_privadas.recepciones where id=rec;
   if found then
     if r.solicitud_id<>p_id or r.lote_id<>lote or r.receptor_id<>actor
        or r.aceptadas<>a or r.retenidas<>t or r.rechazadas<>z or r.motivo<>motivo then
       raise exception 'Clave de recepción en conflicto' using errcode='23505';
     end if;
   else
     if s.estado not in ('Despachada','Parcial') then raise exception 'Solicitud sin saldo por recibir'; end if;
     select coalesce(sum(aceptadas::bigint+retenidas+rechazadas),0) into acumulado
       from operaciones_privadas.recepciones where solicitud_id=p_id;
     recibido:=acumulado+a::bigint+t+z;
     if recibido>s.despachadas then raise exception 'Recepción excede despacho'; end if;
     select * into l from public.lotes where id=lote for update;
     if not found or l.centro_id<>s.centro_id or l.producto_id is distinct from s.producto_id
        or (a>0 and (l.estado_operativo not in ('Pendiente','Habilitado')
          or l.vence<(now() at time zone 'America/La_Paz')::date))
        or not exists(select 1 from operaciones_privadas.productos where id=s.producto_id and estado='Aprobado') then
       raise exception 'Lote o producto no autorizado para recepción';
     end if;
     insert into operaciones_privadas.recepciones(id,solicitud_id,lote_id,receptor_id,aceptadas,retenidas,rechazadas,motivo)
       values(rec,p_id,lote,actor,a,t,z,motivo);
     if a>0 then
       update public.lotes set cantidad=cantidad+a where id=lote;
       insert into public.movimientos(lote_id,tipo,cantidad,detalle,responsable_id,unidad,recepcion_id)
         values(lote,'Entrada',a,'Recepción externa aceptada',actor,'dosis',rec);
     end if;
     update operaciones_privadas.solicitudes_reposicion
     set estado=case when recibido=despachadas then 'Recibida' else 'Parcial' end
     where id=p_id returning * into s;
   end if;
 else raise exception 'Acción inválida';
 end if;
 return jsonb_build_object('id',s.id,'estado',s.estado,'solicitadas',s.solicitadas,'aprobadas',s.aprobadas,
   'despachadas',s.despachadas,'recibidas',(select coalesce(sum(aceptadas::bigint+retenidas+rechazadas),0)
     from operaciones_privadas.recepciones where solicitud_id=s.id));
end $$;
create function public.sal_reposicion(p_accion text,p_id uuid,p_datos jsonb default '{}'::jsonb)
returns jsonb language sql security invoker set search_path='' as $$
 select operaciones_privadas.reposicion(p_accion,p_id,p_datos)
$$;
revoke all on function operaciones_privadas.consultar_protocolos(bigint,bigint),
 public.sal_protocolos(bigint,bigint),operaciones_privadas.reposicion(text,uuid,jsonb),
 public.sal_reposicion(text,uuid,jsonb) from public,anon,authenticated;
grant execute on function operaciones_privadas.consultar_protocolos(bigint,bigint),
 public.sal_protocolos(bigint,bigint),operaciones_privadas.reposicion(text,uuid,jsonb),
 public.sal_reposicion(text,uuid,jsonb) to authenticated;
commit;
