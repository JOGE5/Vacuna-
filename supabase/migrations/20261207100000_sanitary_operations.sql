-- SAL-01/02/03/04: candidato de integración, NO ejecutar en producción.
-- Revisar contratos compartidos y convertir a migración con Supabase CLI tras pruebas.
-- Base: 20261012194000_esquema_inicial.sql. Aplicar solo a DB local desechable.
begin;
create schema operaciones_privadas;
revoke all on schema operaciones_privadas from public, anon, authenticated;
grant usage on schema operaciones_privadas to authenticated;

create table operaciones_privadas.personal_sede (
  perfil_id uuid not null references public.perfiles(id) on delete cascade,
  centro_id bigint not null references public.centros(id),
  activo boolean not null default true,
  primary key (perfil_id, centro_id)
);
-- La asignación de pacientes a sede debe ser revisada por coordinación.
-- No se asignan automáticamente registros existentes.
create table operaciones_privadas.paciente_sede (
  paciente_id bigint not null references public.pacientes(id),
  centro_id bigint not null references public.centros(id),
  primary key (paciente_id, centro_id)
);
create table operaciones_privadas.productos (
 id bigint generated always as identity primary key,
 vacuna_id bigint not null references public.vacunas(id),
 nombre_comercial text not null check(btrim(nombre_comercial)<>''),
 fabricante text not null check(btrim(fabricante)<>''),
 presentacion text not null check(btrim(presentacion)<>''),
 fuente text not null check(btrim(fuente)<>''),
 estado text not null default 'Borrador' check(estado in ('Borrador','Aprobado','Retirado')),
 revisor_id uuid references public.perfiles(id),
 revisado_en timestamptz,
 unique(id,vacuna_id),
 unique(vacuna_id,nombre_comercial,fabricante,presentacion),
 check(estado<>'Aprobado' or (revisor_id is not null and revisado_en is not null))
);
create table operaciones_privadas.atenciones (
  id uuid primary key,
  paciente_id bigint not null references public.pacientes(id),
  centro_id bigint not null references public.centros(id),
  actor_id uuid not null references public.perfiles(id),
  estado text not null default 'En atención' check (estado in ('En atención','Vacunada','No vacunada')),
  vacunacion_id bigint unique references public.vacunaciones(id),
  creado_en timestamptz not null default now(),
  cerrado_en timestamptz,
  check ((estado = 'Vacunada') = (vacunacion_id is not null)),
  check ((estado <> 'En atención') = (cerrado_en is not null))
);
create table operaciones_privadas.operaciones_vacunacion (
  actor_id uuid not null references public.perfiles(id),
  clave uuid not null,
  solicitud jsonb not null,
  vacunacion_id bigint not null unique references public.vacunaciones(id),
  respuesta jsonb not null,
  creado_en timestamptz not null default now(),
  primary key (actor_id, clave)
);
alter table operaciones_privadas.personal_sede enable row level security;
alter table operaciones_privadas.paciente_sede enable row level security;
alter table operaciones_privadas.productos enable row level security;
alter table operaciones_privadas.atenciones enable row level security;
alter table operaciones_privadas.operaciones_vacunacion enable row level security;
revoke all on all tables in schema operaciones_privadas from public, anon, authenticated;

-- Estado administrativo habilitado por personal autorizado; no certifica aptitud física.
-- Los lotes existentes no se habilitan automáticamente.
alter table public.lotes add column estado_operativo text not null default 'Pendiente'
  check (estado_operativo in ('Pendiente','Habilitado','Retenido','Retirado'));
alter table public.lotes add column habilitado_por uuid references public.perfiles(id);
alter table public.lotes add column habilitado_en timestamptz;
alter table public.lotes add constraint lotes_habilitacion_documentada
  check (estado_operativo <> 'Habilitado' or (habilitado_por is not null and habilitado_en is not null));
alter table public.lotes add column producto_id bigint;
alter table public.lotes add constraint lote_producto_vacuna_fk
 foreign key(producto_id,vacuna_id) references operaciones_privadas.productos(id,vacuna_id);
alter table public.lotes add constraint lote_habilitado_producto
 check(estado_operativo <> 'Habilitado' or producto_id is not null);
alter table public.vacunaciones add column producto_id bigint;
alter table public.vacunaciones add constraint vacunacion_producto_vacuna_fk
 foreign key(producto_id,vacuna_id) references operaciones_privadas.productos(id,vacuna_id);
alter table public.movimientos add column vacunacion_id bigint unique references public.vacunaciones(id);
alter table public.movimientos add column responsable_id uuid references public.perfiles(id);
alter table public.movimientos add column unidad text not null default 'dosis' check (unidad = 'dosis');
create index lotes_fefo_operativo_idx on public.lotes (centro_id, vacuna_id, vence, id)
  where estado_operativo = 'Habilitado' and cantidad > 0;

create function operaciones_privadas.sede_asignada(p_centro bigint) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.perfiles p
    join operaciones_privadas.personal_sede s on s.perfil_id = p.id
    where p.id = auth.uid() and p.activo and s.activo and s.centro_id = p_centro
  )
$$;
revoke all on function operaciones_privadas.sede_asignada(bigint) from public, anon, authenticated;

create function operaciones_privadas.autorizado(p_centro bigint) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.es_personal() and operaciones_privadas.sede_asignada(p_centro)
$$;
revoke all on function operaciones_privadas.autorizado(bigint) from public, anon, authenticated;
grant execute on function operaciones_privadas.autorizado(bigint) to authenticated;

create function operaciones_privadas.paciente_autorizado(p_paciente bigint,p_centro bigint)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from operaciones_privadas.paciente_sede s
 where s.paciente_id=p_paciente and (p_centro is null or s.centro_id=p_centro)
 and operaciones_privadas.autorizado(s.centro_id))
$$;
revoke all on function operaciones_privadas.paciente_autorizado(bigint,bigint) from public,anon,authenticated;
grant execute on function operaciones_privadas.paciente_autorizado(bigint,bigint) to authenticated;

create function operaciones_privadas.producto_aprobado(p_producto bigint)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from operaciones_privadas.productos where id=p_producto and estado='Aprobado')
$$;
revoke all on function operaciones_privadas.producto_aprobado(bigint) from public,anon,authenticated;
grant execute on function operaciones_privadas.producto_aprobado(bigint) to authenticated;
-- Cerrar las vías de mutación directa del inventario y registros sensibles.
-- IMPORTANTE: la entrada antigua se deshabilita hasta implementar recepción segura.
revoke insert, update, delete, truncate on public.lotes, public.vacunaciones, public.movimientos, public.pacientes, public.campanas
  from public, anon, authenticated;
revoke execute on function public.registrar_vacunacion(bigint,bigint,bigint,text,date,date,text),
  public.registrar_entrada(bigint,integer) from public, anon, authenticated;
drop policy "Solo personal" on public.pacientes;
drop policy "Personal gestiona" on public.campanas;
create policy pacientes_lectura_sede on public.pacientes for select to authenticated
 using (operaciones_privadas.paciente_autorizado(id,null));
drop policy "Personal gestiona" on public.lotes;
drop policy "Solo personal" on public.vacunaciones;
drop policy "Solo personal" on public.movimientos;
create policy lotes_lectura_sede on public.lotes for select to authenticated
  using (operaciones_privadas.autorizado(centro_id));
create policy vacunaciones_lectura_sede on public.vacunaciones for select to authenticated
  using (operaciones_privadas.autorizado(centro_id));
create policy movimientos_lectura_sede on public.movimientos for select to authenticated
  using (exists (select 1 from public.lotes l where l.id = lote_id
    and operaciones_privadas.autorizado(l.centro_id)));

-- Atención presencial: el operador confirma identidad fuera de esta función.
-- No crea pacientes, ni altera citas del módulo ciudadano.
create function operaciones_privadas.abrir_atencion(
  p_id uuid, p_paciente_id bigint, p_centro_id bigint
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_atencion operaciones_privadas.atenciones;
begin
  if p_id is null or p_paciente_id is null or p_centro_id is null
     or not operaciones_privadas.autorizado(p_centro_id) then
    raise exception 'Atención no autorizada o incompleta' using errcode = '42501';
  end if;
  if not operaciones_privadas.paciente_autorizado(p_paciente_id,p_centro_id) then
    raise exception 'Paciente no autorizado en esta sede' using errcode='42501';
  end if;
  insert into operaciones_privadas.atenciones(id,paciente_id,centro_id,actor_id)
    values (p_id,p_paciente_id,p_centro_id,auth.uid()) on conflict (id) do nothing;
  select * into v_atencion from operaciones_privadas.atenciones where id = p_id;
  if v_atencion.actor_id is distinct from auth.uid()
     or v_atencion.paciente_id is distinct from p_paciente_id
     or v_atencion.centro_id is distinct from p_centro_id then
    raise exception 'Identificador de atención en conflicto' using errcode = '23505';
  end if;
  return p_id;
end $$;
create function public.abrir_atencion_operativa(p_id uuid,p_paciente_id bigint,p_centro_id bigint)
returns uuid language sql security invoker set search_path = '' as $$
  select operaciones_privadas.abrir_atencion(p_id,p_paciente_id,p_centro_id)
$$;

-- Una clave de operación por actor: serializa reintentos incluso con payload distinto.
-- El bloqueo de atención impide repetir el evento con una segunda clave.
-- Lock order: clave -> atención -> campaña -> lote.
create function operaciones_privadas.registrar(
  p_clave uuid, p_atencion_id uuid, p_campana_id bigint, p_lote_id bigint,
  p_dosis text, p_fecha date, p_proxima_cita date, p_observaciones text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_hoy date := (now() at time zone 'America/La_Paz')::date;
  v_atencion operaciones_privadas.atenciones;
  v_previa operaciones_privadas.operaciones_vacunacion;
  v_campana public.campanas;
  v_lote public.lotes;
  v_solicitud jsonb;
  v_respuesta jsonb;
  v_evento bigint;
  v_movimiento bigint;
  v_saldo integer;
begin
  if v_actor is null or p_clave is null or p_atencion_id is null
     or p_campana_id is null or p_lote_id is null or p_dosis is null or p_fecha is null then
    raise exception 'Operación incompleta';
  end if;
  v_solicitud := jsonb_build_object('atencion',p_atencion_id,'campana',p_campana_id,
    'lote',p_lote_id,'dosis',p_dosis,'fecha',p_fecha,'proxima_cita',p_proxima_cita,
    'observaciones',coalesce(p_observaciones,''));
  perform pg_advisory_xact_lock(hashtextextended(v_actor::text || ':' || p_clave::text,0));
  select * into v_atencion from operaciones_privadas.atenciones where id = p_atencion_id for update;
  if not found or v_atencion.actor_id is distinct from v_actor
     or not operaciones_privadas.autorizado(v_atencion.centro_id)
     or not operaciones_privadas.paciente_autorizado(v_atencion.paciente_id,v_atencion.centro_id) then
    raise exception 'Atención no autorizada' using errcode = '42501';
  end if;
  select * into v_previa from operaciones_privadas.operaciones_vacunacion
    where actor_id = v_actor and clave = p_clave;
  if found then
    if v_previa.solicitud <> v_solicitud then
      raise exception 'Clave utilizada con otra solicitud' using errcode = '23505';
    end if;
    return v_previa.respuesta;
  end if;
  if v_atencion.estado <> 'En atención' then
    raise exception 'Atención ya cerrada';
  end if;
  -- Piloto en línea para jornada actual: los registros históricos requieren otro flujo.
  if p_fecha <> v_hoy or (p_proxima_cita is not null and p_proxima_cita <= p_fecha)
     or length(coalesce(p_observaciones,'')) > 200 then
    raise exception 'Fecha u observaciones inválidas';
  end if;
  if p_dosis not in ('Dosis 1','Dosis 2','Dosis de refuerzo') then
    raise exception 'Etiqueta de dosis incompatible con catálogo actual';
  end if;
  select * into v_campana from public.campanas where id = p_campana_id for update;
  if not found or v_campana.centro_id <> v_atencion.centro_id
     or v_campana.estado <> 'Activa' or p_fecha not between v_campana.fecha_inicio and v_campana.fecha_fin then
    raise exception 'Campaña no disponible en esta sede y fecha';
  end if;
  select * into v_lote from public.lotes where id = p_lote_id for update;
  if not found or v_lote.centro_id <> v_atencion.centro_id
     or v_lote.vacuna_id <> v_campana.vacuna_id
     or not operaciones_privadas.producto_aprobado(v_lote.producto_id)
     or v_lote.estado_operativo <> 'Habilitado'
     or v_lote.vence < v_hoy or v_lote.cantidad < 1 then
    raise exception 'Lote no utilizable en esta operación';
  end if;
  update public.lotes set cantidad = cantidad - 1
    where id = p_lote_id and cantidad > 0 returning cantidad into v_saldo;
  if not found then raise exception 'No hay dosis disponibles'; end if;
  insert into public.vacunaciones(paciente_id,campana_id,vacuna_id,producto_id,dosis,lote_codigo,lote_id,
    centro_id,responsable_id,fecha,proxima_cita,observaciones)
    values (v_atencion.paciente_id,v_campana.id,v_lote.vacuna_id,v_lote.producto_id,p_dosis,v_lote.codigo,v_lote.id,
      v_atencion.centro_id,v_actor,p_fecha,p_proxima_cita,coalesce(p_observaciones,''))
    returning id into v_evento;
  insert into public.movimientos(lote_id,tipo,cantidad,detalle,vacunacion_id,responsable_id,unidad)
    values (v_lote.id,'Salida',1,'Vacunación',v_evento,v_actor,'dosis')
    returning id into v_movimiento;
  update public.campanas set aplicadas = aplicadas + 1 where id = v_campana.id;
  update operaciones_privadas.atenciones set estado = 'Vacunada',vacunacion_id = v_evento,cerrado_en = now()
    where id = p_atencion_id;
  v_respuesta := jsonb_build_object('vacunacion_id',v_evento,'movimiento_id',v_movimiento,
    'atencion_id',p_atencion_id,'saldo_confirmado',v_saldo);
  insert into operaciones_privadas.operaciones_vacunacion(actor_id,clave,solicitud,vacunacion_id,respuesta)
    values (v_actor,p_clave,v_solicitud,v_evento,v_respuesta);
  return v_respuesta;
end $$;
create function public.registrar_vacunacion_operativa(
  p_clave uuid,p_atencion_id uuid,p_campana_id bigint,p_lote_id bigint,p_dosis text,p_fecha date,
  p_proxima_cita date default null,p_observaciones text default ''
) returns jsonb language sql security invoker set search_path = '' as $$
  select operaciones_privadas.registrar(p_clave,p_atencion_id,p_campana_id,p_lote_id,p_dosis,p_fecha,p_proxima_cita,p_observaciones)
$$;

-- Consulta de compatibilidad por vacuna. Para selección operativa usar FEFO por producto/presentación.
create function public.lotes_fefo_operativos(p_centro_id bigint,p_vacuna_id bigint)
returns table(id bigint,codigo text,vence date,cantidad integer)
language sql stable security invoker set search_path = '' as $$
  select l.id,l.codigo,l.vence,l.cantidad from public.lotes l
  where operaciones_privadas.autorizado(p_centro_id)
    and l.centro_id = p_centro_id and l.vacuna_id = p_vacuna_id
    and l.estado_operativo = 'Habilitado' and l.cantidad > 0
    and operaciones_privadas.producto_aprobado(l.producto_id)
    and l.vence >= (now() at time zone 'America/La_Paz')::date
  order by l.vence,l.id
$$;

create function operaciones_privadas.productos_operativos(p_centro_id bigint,p_vacuna_id bigint)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not operaciones_privadas.autorizado(p_centro_id) then
  raise exception 'Sede no autorizada' using errcode='42501'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'nombre',p.nombre_comercial,
  'fabricante',p.fabricante,'presentacion',p.presentacion) order by p.nombre_comercial,p.id)
  from operaciones_privadas.productos p where p.vacuna_id=p_vacuna_id and p.estado='Aprobado'),'[]'::jsonb);
end $$;
create function public.sal_productos_operativos(p_centro_id bigint,p_vacuna_id bigint)
returns jsonb language sql stable security invoker set search_path='' as $$
 select operaciones_privadas.productos_operativos(p_centro_id,p_vacuna_id)
$$;
create function public.sal_lotes_producto(p_centro_id bigint,p_producto_id bigint)
returns table(id bigint,codigo text,vence date,cantidad integer)
language sql stable security invoker set search_path='' as $$
 select l.id,l.codigo,l.vence,l.cantidad from public.lotes l
 where l.centro_id=p_centro_id and l.producto_id=p_producto_id
 and operaciones_privadas.autorizado(p_centro_id)
 and operaciones_privadas.producto_aprobado(p_producto_id)
 and l.estado_operativo='Habilitado' and l.cantidad>0
 and l.vence >= (now() at time zone 'America/La_Paz')::date
 order by l.vence,l.id
$$;
revoke all on function operaciones_privadas.productos_operativos(bigint,bigint),
 public.sal_productos_operativos(bigint,bigint),public.sal_lotes_producto(bigint,bigint) from public,anon,authenticated;
grant execute on function operaciones_privadas.productos_operativos(bigint,bigint),
 public.sal_productos_operativos(bigint,bigint),public.sal_lotes_producto(bigint,bigint) to authenticated;

-- Compatibilidad de proyección pública: no exponer cantidades ni lotes pendientes.
-- NO representa stock comprometido/cupos; contrato SAL-07 pendiente.
create or replace function public.vacunas_disponibles()
returns table(centro_id bigint,vacuna text)
language sql stable security definer set search_path = '' as $$
  select distinct l.centro_id,v.nombre from public.lotes l
  join public.vacunas v on v.id = l.vacuna_id
  where l.estado_operativo = 'Habilitado' and l.cantidad > 0
    and operaciones_privadas.producto_aprobado(l.producto_id)
    and l.vence >= (now() at time zone 'America/La_Paz')::date
  order by 1,2
$$;
revoke all on function operaciones_privadas.abrir_atencion(uuid,bigint,bigint),
  operaciones_privadas.registrar(uuid,uuid,bigint,bigint,text,date,date,text),
  public.abrir_atencion_operativa(uuid,bigint,bigint),
  public.registrar_vacunacion_operativa(uuid,uuid,bigint,bigint,text,date,date,text),
  public.lotes_fefo_operativos(bigint,bigint) from public, anon, authenticated;
grant execute on function operaciones_privadas.abrir_atencion(uuid,bigint,bigint),
  operaciones_privadas.registrar(uuid,uuid,bigint,bigint,text,date,date,text),
  public.abrir_atencion_operativa(uuid,bigint,bigint),
  public.registrar_vacunacion_operativa(uuid,uuid,bigint,bigint,text,date,date,text),
  public.lotes_fefo_operativos(bigint,bigint) to authenticated;
revoke all on function public.vacunas_disponibles() from public;
grant execute on function public.vacunas_disponibles() to anon, authenticated;
commit;
