-- Experiencia ciudadana: directorio verificable, agenda por sede, franjas,
-- citas, fotos y contenido público versionado.

create extension if not exists postgis with schema extensions;

-- Directorio -----------------------------------------------------------------

alter table public.centros
  add column if not exists municipio text
    check (municipio in ('La Paz', 'El Alto'));

alter table public.centros
  add column if not exists codigo_snis text,
  add column if not exists zona text not null default '',
  add column if not exists referencia text not null default '',
  add column if not exists telefono text not null default '',
  add column if not exists accesibilidad text not null default '',
  add column if not exists fuente_url text,
  add column if not exists fecha_verificacion date,
  add column if not exists estado_verificacion text not null default 'pendiente'
    check (estado_verificacion in ('verificado', 'pendiente', 'dato_prueba')),
  add column if not exists ofrece_vacunacion boolean not null default false,
  add column if not exists ubicacion extensions.geography(Point, 4326)
    generated always as (
      extensions.st_setsrid(extensions.st_makepoint(lng, lat), 4326)::extensions.geography
    ) stored;

alter table public.centros
  add constraint centros_verificado_con_fuente
    check (estado_verificacion <> 'verificado'
           or (coalesce(fuente_url ~ '^https://', false) and fecha_verificacion is not null));

-- El catálogo RPC oculta las coordenadas pendientes. La tabla heredada no
-- puede eludir esa proyección con una lectura anónima o autenticada.
drop policy "Lectura pública" on public.centros;
create policy centros_directorio_clasificado on public.centros for select to anon,authenticated
  using (estado_verificacion in ('verificado','dato_prueba'));

create unique index if not exists centros_codigo_snis_key
  on public.centros (codigo_snis) where codigo_snis is not null;
create index if not exists centros_ubicacion_idx
  on public.centros using gist (ubicacion);
create index if not exists centros_municipio_idx on public.centros (municipio);

alter table public.campanas
  add column if not exists suspendida boolean not null default false,
  add column if not exists motivo_suspension text not null default '';

-- Esquema privado --------------------------------------------------------------

create schema if not exists ciudadania;
revoke all on schema ciudadania from public, anon, authenticated;

create table ciudadania.agendas (
  id bigint generated always as identity primary key,
  centro_id bigint not null references public.centros (id),
  dia_semana smallint not null check (dia_semana between 1 and 7),
  apertura time not null,
  cierre time not null,
  duracion_min smallint not null check (duracion_min between 10 and 240),
  capacidad smallint not null check (capacidad between 1 and 200),
  vigente boolean not null default true,
  actualizada_por uuid references public.perfiles (id) on delete set null,
  actualizada_en timestamptz not null default now(),
  check (cierre > apertura),
  unique (centro_id, dia_semana, apertura)
);

create table ciudadania.franjas (
  id bigint generated always as identity primary key,
  centro_id bigint not null references public.centros (id),
  inicio timestamptz not null,
  fin timestamptz not null,
  capacidad integer not null check (capacidad > 0),
  reservadas integer not null default 0,
  estado text not null default 'activa' check (estado in ('activa', 'suspendida')),
  check (fin > inicio),
  check (reservadas between 0 and capacidad),
  unique (centro_id, inicio)
);
create index franjas_centro_inicio_idx on ciudadania.franjas (centro_id, inicio);

create table ciudadania.citas (
  id uuid primary key default gen_random_uuid(),
  codigo text not null unique,
  ciudadano_id uuid not null references auth.users (id) on delete cascade,
  franja_id bigint not null references ciudadania.franjas (id),
  centro_id bigint not null references public.centros (id),
  vacuna_id bigint not null references public.vacunas (id),
  campana_id bigint references public.campanas (id) on delete set null,
  nombre text not null check (char_length(btrim(nombre)) between 2 and 120),
  documento text not null check (char_length(btrim(documento)) between 5 and 25),
  estado text not null default 'confirmada'
    check (estado in ('confirmada', 'cancelada', 'llegada', 'atendida',
                      'no_asistio', 'no_vacunado')),
  clave_idempotencia uuid not null,
  huella text not null,
  creada_en timestamptz not null default now(),
  actualizada_en timestamptz not null default now(),
  unique (ciudadano_id, clave_idempotencia)
);
create unique index citas_una_vigente_por_vacuna
  on ciudadania.citas (ciudadano_id, vacuna_id)
  where estado in ('confirmada', 'llegada');
create index citas_franja_idx on ciudadania.citas (franja_id);
create index citas_ciudadano_idx on ciudadania.citas (ciudadano_id);

create table ciudadania.citas_historial (
  id bigint generated always as identity primary key,
  cita_id uuid not null references ciudadania.citas (id) on delete cascade,
  accion text not null,
  estado_anterior text,
  estado_nuevo text not null,
  franja_anterior bigint,
  franja_nueva bigint,
  actor_id uuid,
  creado_en timestamptz not null default now()
);
create index citas_historial_cita_idx on ciudadania.citas_historial (cita_id);

create table ciudadania.fotos_centro (
  id bigint generated always as identity primary key,
  centro_id bigint not null references public.centros (id) on delete cascade,
  ruta text not null unique,
  descripcion text not null check (char_length(btrim(descripcion)) between 5 and 200),
  autorizada_por text not null check (btrim(autorizada_por) <> ''),
  licencia text not null default '',
  orden smallint not null default 0,
  publicada boolean not null default false,
  creada_en timestamptz not null default now()
);

create table ciudadania.contenido_publico (
  id bigint generated always as identity primary key,
  vacuna_id bigint references public.vacunas (id),
  tema text not null check (tema in ('enfermedad', 'destinatarios', 'requisitos',
                                     'preguntas', 'cuidados')),
  titulo text not null check (btrim(titulo) <> ''),
  contenido text not null check (btrim(contenido) <> ''),
  fuente_url text not null check (fuente_url ~ '^https://'),
  version text not null,
  fecha_revision date,
  estado text not null default 'borrador'
    check (estado in ('borrador', 'en_revision', 'aprobado', 'retirado')),
  aprobado_por_rol text,
  check (estado <> 'aprobado' or (fecha_revision is not null and aprobado_por_rol is not null)),
  unique (vacuna_id, tema, version)
);

alter table ciudadania.agendas enable row level security;
alter table ciudadania.franjas enable row level security;
alter table ciudadania.citas enable row level security;
alter table ciudadania.citas_historial enable row level security;
alter table ciudadania.fotos_centro enable row level security;
alter table ciudadania.contenido_publico enable row level security;

-- Utilidades -------------------------------------------------------------------

create function ciudadania.hoy() returns date
language sql stable set search_path = ''
as $$ select (now() at time zone 'America/La_Paz')::date $$;

create function ciudadania.estado_campana(c public.campanas) returns text
language sql stable set search_path = ''
as $$
  select case
    when c.suspendida then 'Suspendida'
    when ciudadania.hoy() < c.fecha_inicio then 'Próxima'
    when c.estado = 'Finalizada' or ciudadania.hoy() > c.fecha_fin then 'Finalizada'
    else 'Activa'
  end
$$;

create function ciudadania.normalizar_documento(p text) returns text
language sql immutable set search_path = ''
as $$ select upper(regexp_replace(btrim(coalesce(p, '')), '\s+', ' ', 'g')) $$;

create function ciudadania.nuevo_codigo() returns text
language plpgsql volatile set search_path = ''
as $$
declare
  alfabeto constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  bytes bytea := extensions.gen_random_bytes(8);
  r text := 'VP-';
begin
  for i in 0..7 loop
    r := r || substr(alfabeto, (get_byte(bytes, i) % length(alfabeto)) + 1, 1);
  end loop;
  return r;
end;
$$;

create function ciudadania.vacuna_ofrecida(p_centro bigint, p_vacuna bigint, p_dia date)
returns bigint
language sql stable set search_path = ''
as $$
  select c.id
  from public.campanas c
  where c.centro_id = p_centro
    and c.vacuna_id = p_vacuna
    and not c.suspendida and c.estado <> 'Finalizada'
    and p_dia between c.fecha_inicio and c.fecha_fin
    and exists (
      select 1 from public.lotes l
      where l.centro_id = p_centro and l.vacuna_id = p_vacuna
        and l.cantidad > 0 and l.vence >= p_dia
        and l.estado_operativo = 'Habilitado'
        and operaciones_privadas.producto_aprobado(l.producto_id)
    )
  order by c.fecha_fin
  limit 1
$$;

create function ciudadania.cita_json(p ciudadania.citas) returns jsonb
language sql stable set search_path = ''
as $$
  select jsonb_build_object(
    'id', p.id,
    'codigo', p.codigo,
    'estado', p.estado,
    'centro_id', p.centro_id,
    'centro', ce.nombre,
    'direccion', ce.direccion,
    'vacuna_id', p.vacuna_id,
    'vacuna', v.nombre,
    'campana_id', p.campana_id,
    'franja_id', f.id,
    'inicio', f.inicio,
    'fin', f.fin,
    'nombre', p.nombre,
    'creada_en', p.creada_en,
    'actualizada_en', p.actualizada_en
  )
  from ciudadania.franjas f
  join public.centros ce on ce.id = p.centro_id
  join public.vacunas v on v.id = p.vacuna_id
  where f.id = p.franja_id
$$;

-- Consultas públicas -----------------------------------------------------------

create function public.cit_catalogo() returns jsonb
language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'generado_en', now(),
    'centros', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', ce.id,
        'nombre', ce.nombre,
        'direccion', ce.direccion,
        'municipio', ce.municipio,
        'zona', ce.zona,
        'referencia', ce.referencia,
        'telefono', case when ce.estado_verificacion<>'pendiente' then ce.telefono end,
        'horario', ce.horario,
        'accesibilidad', ce.accesibilidad,
        'lat', case when ce.estado_verificacion <> 'pendiente' then ce.lat end,
        'lng', case when ce.estado_verificacion <> 'pendiente' then ce.lng end,
        'estado_verificacion', ce.estado_verificacion,
        'fuente_url', ce.fuente_url,
        'fecha_verificacion', ce.fecha_verificacion,
        'ofrece_vacunacion', (ce.abierto and ce.ofrece_vacunacion),
        'agenda', coalesce((
          select jsonb_agg(jsonb_build_object(
            'dia', a.dia_semana, 'apertura', a.apertura, 'cierre', a.cierre
          ) order by a.dia_semana, a.apertura)
          from ciudadania.agendas a
          where a.centro_id = ce.id and a.vigente and ce.abierto
        ), '[]'::jsonb),
        'vacunas', coalesce((
          select jsonb_agg(distinct v.nombre)
          from public.lotes l join public.vacunas v on v.id = l.vacuna_id
          where l.centro_id = ce.id and l.cantidad > 0
            and l.vence >= ciudadania.hoy() and l.estado_operativo = 'Habilitado'
            and operaciones_privadas.producto_aprobado(l.producto_id)
        ), '[]'::jsonb),
        'fotos', coalesce((
          select jsonb_agg(jsonb_build_object(
            'ruta', fo.ruta, 'descripcion', fo.descripcion,
            'autorizada_por', fo.autorizada_por, 'licencia', fo.licencia
          ) order by fo.orden, fo.id)
          from ciudadania.fotos_centro fo
          where fo.centro_id = ce.id and fo.publicada and ce.abierto
            and ce.estado_verificacion = 'verificado'
            and btrim(fo.licencia) <> '' and split_part(fo.ruta,'/',1) = ce.id::text
        ), '[]'::jsonb)
      ) order by ce.municipio nulls last, ce.nombre)
      from public.centros ce
    ), '[]'::jsonb),
    'campanas', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id,
        'nombre', c.nombre,
        'descripcion', c.descripcion,
        'vacuna_id', c.vacuna_id,
        'vacuna', v.nombre,
        'poblacion_objetivo', c.poblacion_objetivo,
        'centro_id', c.centro_id,
        'fecha_inicio', c.fecha_inicio,
        'fecha_fin', c.fecha_fin,
        'estado', ciudadania.estado_campana(c),
        'motivo_suspension', c.motivo_suspension
      ) order by c.fecha_inicio)
      from public.campanas c
      join public.vacunas v on v.id = c.vacuna_id
      join public.centros ce on ce.id = c.centro_id and ce.abierto
      where ciudadania.estado_campana(c) <> 'Finalizada'
    ), '[]'::jsonb),
    'contenido', coalesce((
      select jsonb_agg(jsonb_build_object(
        'vacuna_id', cp.vacuna_id, 'tema', cp.tema, 'titulo', cp.titulo,
        'contenido', cp.contenido, 'fuente_url', cp.fuente_url,
        'version', cp.version, 'fecha_revision', cp.fecha_revision
      ) order by cp.vacuna_id, cp.tema)
      from ciudadania.contenido_publico cp
      where cp.estado = 'aprobado'
    ), '[]'::jsonb)
  )
$$;

create function public.cit_franjas(p_centro bigint, p_desde date, p_hasta date)
returns table (id bigint, inicio timestamptz, fin timestamptz, disponibles integer, estado text)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if p_desde is null or p_hasta is null or p_hasta < p_desde then
    raise exception 'Rango de fechas inválido' using errcode = '22023';
  end if;
  if p_hasta - p_desde > 31 then
    raise exception 'El rango no puede superar 31 días' using errcode = '22023';
  end if;
  return query
    select f.id, f.inicio, f.fin, f.capacidad - f.reservadas, f.estado
    from ciudadania.franjas f
    join public.centros ce on ce.id = f.centro_id and ce.abierto
    where f.centro_id = p_centro
      and f.inicio > now()
      and (f.inicio at time zone 'America/La_Paz')::date between p_desde and p_hasta
    order by f.inicio;
end;
$$;

-- Citas del ciudadano ----------------------------------------------------------

create function public.cit_mis_citas() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if public.regional_rol() is distinct from 'Ciudadano' then
    raise exception 'Se requiere una cuenta ciudadana activa para ver tus citas' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(ciudadania.cita_json(c) order by f.inicio desc)
    from ciudadania.citas c
    join ciudadania.franjas f on f.id = c.franja_id
    where c.ciudadano_id = (select auth.uid())
  ), '[]'::jsonb);
end;
$$;

create function public.cit_reservar(
  p_franja bigint,
  p_vacuna bigint,
  p_nombre text,
  p_documento text,
  p_clave uuid
) returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_usuario uuid := (select auth.uid());
  v_nombre text := regexp_replace(btrim(coalesce(p_nombre, '')), '\s+', ' ', 'g');
  v_documento text := ciudadania.normalizar_documento(p_documento);
  v_huella text;
  v_previa ciudadania.citas;
  v_franja ciudadania.franjas;
  v_centro public.centros;
  v_campana bigint;
  v_cita ciudadania.citas;
begin
  if public.regional_rol() is distinct from 'Ciudadano' then
    raise exception 'Se requiere una cuenta ciudadana activa para reservar' using errcode = '42501';
  end if;
  if p_clave is null then
    raise exception 'Falta la clave de la solicitud' using errcode = '22023';
  end if;
  if char_length(v_nombre) < 2 or char_length(v_nombre) > 120
     or v_nombre !~ '^[[:alpha:]][[:alpha:] .''-]*$' then
    raise exception 'Escribe el nombre de la persona' using errcode = '22023';
  end if;
  if char_length(v_documento) not between 5 and 25
     or v_documento !~ '^[A-Z0-9 -]+$' then
    raise exception 'Documento inválido' using errcode = '22023';
  end if;

  v_huella := encode(extensions.digest(
    jsonb_build_array(p_franja, p_vacuna, v_nombre, v_documento)::text,'sha256'), 'hex');

  select * into v_previa from ciudadania.citas
  where ciudadano_id = v_usuario and clave_idempotencia = p_clave;
  if found then
    if v_previa.huella <> v_huella then
      raise exception 'Esta solicitud ya se usó con otros datos' using errcode = '22023';
    end if;
    return ciudadania.cita_json(v_previa) || jsonb_build_object('repetida', true);
  end if;

  select * into v_franja from ciudadania.franjas where id = p_franja for update;
  if not found then
    raise exception 'La franja no existe' using errcode = 'P0002';
  end if;

  select * into v_previa from ciudadania.citas
  where ciudadano_id = v_usuario and clave_idempotencia = p_clave;
  if found then
    if v_previa.huella <> v_huella then
      raise exception 'Esta solicitud ya se usó con otros datos' using errcode = '22023';
    end if;
    return ciudadania.cita_json(v_previa) || jsonb_build_object('repetida', true);
  end if;

  if v_franja.estado <> 'activa' then
    raise exception 'La atención en esa franja está suspendida' using errcode = 'P0001';
  end if;
  if v_franja.inicio <= now() then
    raise exception 'La franja ya pasó' using errcode = 'P0001';
  end if;

  select * into v_centro from public.centros where id = v_franja.centro_id;
  if not v_centro.abierto or not v_centro.ofrece_vacunacion then
    raise exception 'El centro no ofrece vacunación con cita' using errcode = 'P0001';
  end if;

  v_campana := ciudadania.vacuna_ofrecida(
    v_centro.id, p_vacuna, (v_franja.inicio at time zone 'America/La_Paz')::date);
  -- Bloquea la campaña frente a cambios incompatibles de Operación.
  perform 1 from public.campanas c where c.id=v_campana
    and not c.suspendida and c.estado<>'Finalizada'
    and ((v_franja.inicio at time zone 'America/La_Paz')::date between c.fecha_inicio and c.fecha_fin)
    for share;
  if not found then
    raise exception 'Esa vacuna no está disponible en el centro para ese día'
      using errcode = 'P0001';
  end if;

  if exists (
    select 1 from ciudadania.citas
    where ciudadano_id = v_usuario and vacuna_id = p_vacuna
      and estado in ('confirmada', 'llegada')
  ) then
    raise exception 'Ya tienes una cita vigente para esa vacuna' using errcode = '23505';
  end if;

  if v_franja.reservadas >= v_franja.capacidad then
    raise exception 'No quedan cupos en esa franja' using errcode = 'P0001';
  end if;

  loop
    begin
      insert into ciudadania.citas (
        codigo, ciudadano_id, franja_id, centro_id, vacuna_id, campana_id,
        nombre, documento, clave_idempotencia, huella
      ) values (
        ciudadania.nuevo_codigo(), v_usuario, v_franja.id, v_centro.id, p_vacuna,
        v_campana, v_nombre, v_documento, p_clave, v_huella
      ) returning * into v_cita;
      exit;
    exception when unique_violation then
      select * into v_previa from ciudadania.citas
      where ciudadano_id = v_usuario and clave_idempotencia = p_clave;
      if found then
        if v_previa.huella <> v_huella then
          raise exception 'Esta solicitud ya se usó con otros datos' using errcode = '22023';
        end if;
        return ciudadania.cita_json(v_previa) || jsonb_build_object('repetida', true);
      end if;
      if exists (select 1 from ciudadania.citas
                 where ciudadano_id = v_usuario and vacuna_id = p_vacuna
                   and estado in ('confirmada', 'llegada')) then
        raise exception 'Ya tienes una cita vigente para esa vacuna' using errcode = '23505';
      end if;
    end;
  end loop;

  update ciudadania.franjas set reservadas = reservadas + 1 where id = v_franja.id;
  insert into ciudadania.citas_historial (cita_id, accion, estado_nuevo, franja_nueva, actor_id)
  values (v_cita.id, 'reserva', v_cita.estado, v_franja.id, v_usuario);

  return ciudadania.cita_json(v_cita) || jsonb_build_object('repetida', false);
end;
$$;

create function public.cit_cancelar(p_cita uuid) returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_usuario uuid := (select auth.uid());
  v_cita ciudadania.citas;
  v_franja ciudadania.franjas;
begin
  if public.regional_rol() is distinct from 'Ciudadano' then
    raise exception 'Se requiere una cuenta ciudadana activa para cancelar' using errcode = '42501';
  end if;
  select * into v_cita from ciudadania.citas
  where id = p_cita and ciudadano_id = v_usuario for update;
  if not found then
    raise exception 'La cita no existe' using errcode = 'P0002';
  end if;
  if v_cita.estado = 'cancelada' then
    return ciudadania.cita_json(v_cita);
  end if;
  if v_cita.estado <> 'confirmada' then
    raise exception 'La cita ya fue atendida y no se puede cancelar' using errcode = 'P0001';
  end if;
  select * into v_franja from ciudadania.franjas where id = v_cita.franja_id for update;
  if v_franja.inicio <= now() then
    raise exception 'La hora de la cita ya pasó' using errcode = 'P0001';
  end if;

  update ciudadania.franjas set reservadas = reservadas - 1 where id = v_franja.id;
  update ciudadania.citas set estado = 'cancelada', actualizada_en = now()
  where id = v_cita.id returning * into v_cita;
  insert into ciudadania.citas_historial (
    cita_id, accion, estado_anterior, estado_nuevo, franja_anterior, actor_id)
  values (v_cita.id, 'cancelacion', 'confirmada', 'cancelada', v_franja.id, v_usuario);
  return ciudadania.cita_json(v_cita);
end;
$$;

create function public.cit_reprogramar(p_cita uuid, p_franja bigint) returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_usuario uuid := (select auth.uid());
  v_cita ciudadania.citas;
  v_actual ciudadania.franjas;
  v_nueva ciudadania.franjas;
  v_campana bigint;
begin
  if public.regional_rol() is distinct from 'Ciudadano' then
    raise exception 'Se requiere una cuenta ciudadana activa para reprogramar' using errcode = '42501';
  end if;
  select * into v_cita from ciudadania.citas
  where id = p_cita and ciudadano_id = v_usuario for update;
  if not found then
    raise exception 'La cita no existe' using errcode = 'P0002';
  end if;
  if v_cita.franja_id = p_franja and v_cita.estado = 'confirmada' then
    return ciudadania.cita_json(v_cita);
  end if;
  if v_cita.estado <> 'confirmada' then
    raise exception 'Solo se reprograma una cita confirmada' using errcode = 'P0001';
  end if;

  perform 1 from ciudadania.franjas
  where id in (v_cita.franja_id, p_franja)
  order by id
  for update;

  select * into v_actual from ciudadania.franjas where id = v_cita.franja_id;
  select * into v_nueva from ciudadania.franjas where id = p_franja;
  if not found then
    raise exception 'La franja no existe' using errcode = 'P0002';
  end if;
  if v_actual.inicio <= now() then
    raise exception 'La hora de la cita ya pasó' using errcode = 'P0001';
  end if;
  if v_nueva.centro_id <> v_cita.centro_id then
    raise exception 'Para cambiar de centro, cancela y reserva de nuevo' using errcode = 'P0001';
  end if;
  if v_nueva.estado <> 'activa' then
    raise exception 'La atención en esa franja está suspendida' using errcode = 'P0001';
  end if;
  if v_nueva.inicio <= now() then
    raise exception 'La franja ya pasó' using errcode = 'P0001';
  end if;
  if v_nueva.reservadas >= v_nueva.capacidad then
    raise exception 'No quedan cupos en esa franja' using errcode = 'P0001';
  end if;
  v_campana := ciudadania.vacuna_ofrecida(
    v_cita.centro_id, v_cita.vacuna_id, (v_nueva.inicio at time zone 'America/La_Paz')::date);
  -- Bloquea la campaña frente a cambios incompatibles de Operación.
  perform 1 from public.campanas c where c.id=v_campana
    and not c.suspendida and c.estado<>'Finalizada'
    and ((v_nueva.inicio at time zone 'America/La_Paz')::date between c.fecha_inicio and c.fecha_fin)
    for share;
  if not found then
    raise exception 'Esa vacuna no está disponible en el centro para ese día'
      using errcode = 'P0001';
  end if;

  update ciudadania.franjas set reservadas = reservadas - 1 where id = v_actual.id;
  update ciudadania.franjas set reservadas = reservadas + 1 where id = v_nueva.id;
  update ciudadania.citas
  set franja_id = v_nueva.id, campana_id = v_campana, actualizada_en = now()
  where id = v_cita.id returning * into v_cita;
  insert into ciudadania.citas_historial (
    cita_id, accion, estado_anterior, estado_nuevo, franja_anterior, franja_nueva, actor_id)
  values (v_cita.id, 'reprogramacion', 'confirmada', 'confirmada',
          v_actual.id, v_nueva.id, v_usuario);
  return ciudadania.cita_json(v_cita);
end;
$$;

-- Operación de la sede (personal) -------------------------------------------------

create function public.cit_configurar_agenda(
  p_centro bigint,
  p_dia smallint,
  p_apertura time,
  p_cierre time,
  p_duracion_min smallint,
  p_capacidad smallint,
  p_vigente boolean default true
) returns bigint
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_id bigint;
begin
  if not operaciones_privadas.autorizado(p_centro) or not public.regional_aal2() then
    raise exception 'Solo el personal asignado con MFA configura la agenda' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('agenda-sede:'||p_centro::text, 0));
  if p_vigente and exists (
    select 1 from ciudadania.agendas
    where centro_id=p_centro and dia_semana=p_dia and vigente
      and apertura<>p_apertura and p_apertura<cierre and apertura<p_cierre
  ) then
    raise exception 'La agenda se superpone con otro horario' using errcode = '22023';
  end if;
  insert into ciudadania.agendas (
    centro_id, dia_semana, apertura, cierre, duracion_min, capacidad, vigente,
    actualizada_por)
  values (p_centro, p_dia, p_apertura, p_cierre, p_duracion_min, p_capacidad,
          p_vigente, (select auth.uid()))
  on conflict (centro_id, dia_semana, apertura) do update
    set cierre = excluded.cierre,
        duracion_min = excluded.duracion_min,
        capacidad = excluded.capacidad,
        vigente = excluded.vigente,
        actualizada_por = excluded.actualizada_por,
        actualizada_en = now()
  returning id into v_id;
  return v_id;
end;
$$;

create function ciudadania.generar_franjas(p_centro bigint, p_desde date, p_hasta date)
returns integer
language plpgsql volatile set search_path = ''
as $$
declare
  v_total integer;
begin
  if p_desde is null or p_hasta is null or p_hasta < p_desde or p_hasta - p_desde > 60 then
    raise exception 'Rango de fechas inválido (máximo 60 días)' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('agenda-sede:'||p_centro::text, 0));
  insert into ciudadania.franjas (centro_id, inicio, fin, capacidad)
  select a.centro_id,
         ((d.dia + t.hora) at time zone 'America/La_Paz'),
         ((d.dia + t.hora + make_interval(mins => a.duracion_min)) at time zone 'America/La_Paz'),
         a.capacidad
  from ciudadania.agendas a
  cross join lateral (
    select g::date as dia from generate_series(p_desde, p_hasta, interval '1 day') g
  ) d
  cross join lateral (
    select a.apertura + make_interval(mins => a.duracion_min * n) as hora
    from generate_series(
      0, floor(extract(epoch from (a.cierre - a.apertura)) / 60 / a.duracion_min)::int - 1
    ) n
  ) t
  where a.centro_id = p_centro
    and a.vigente
    and extract(isodow from d.dia) = a.dia_semana
    and not exists (
      select 1 from ciudadania.franjas previa where previa.centro_id=p_centro
        and previa.inicio < ((d.dia + t.hora + make_interval(mins => a.duracion_min)) at time zone 'America/La_Paz')
        and previa.fin > ((d.dia + t.hora) at time zone 'America/La_Paz')
    )
  on conflict (centro_id, inicio) do nothing;
  get diagnostics v_total = row_count;
  return v_total;
end;
$$;

create function public.cit_generar_franjas(p_centro bigint, p_desde date, p_hasta date)
returns integer
language plpgsql volatile security definer set search_path = ''
as $$
begin
  if not operaciones_privadas.autorizado(p_centro) or not public.regional_aal2() then
    raise exception 'Solo el personal asignado con MFA genera franjas' using errcode = '42501';
  end if;
  return ciudadania.generar_franjas(p_centro, p_desde, p_hasta);
end;
$$;

create function public.cit_suspender_franja(p_franja bigint, p_suspendida boolean)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare v_franja ciudadania.franjas;
begin
  select * into v_franja from ciudadania.franjas where id=p_franja for update;
  if not found or not operaciones_privadas.autorizado(v_franja.centro_id) or not public.regional_aal2() then
    raise exception 'Franja fuera del alcance' using errcode = '42501';
  end if;
  if p_suspendida is null then
    raise exception 'Indica el nuevo estado' using errcode = '22023';
  end if;
  if p_suspendida and v_franja.reservadas > 0 then
    raise exception 'La franja tiene citas y requiere reprogramación' using errcode = 'P0001';
  end if;
  update ciudadania.franjas
  set estado = case when p_suspendida then 'suspendida' else 'activa' end
  where id = p_franja;
end;
$$;

create function public.cit_marcar_estado(p_cita uuid, p_estado text) returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_cita ciudadania.citas;
  v_franja ciudadania.franjas;
  v_anterior text;
begin
  select * into v_cita from ciudadania.citas where id=p_cita for update;
  if not found or not operaciones_privadas.autorizado(v_cita.centro_id) then
    raise exception 'Solo el personal asignado accede a esta cita' using errcode = '42501';
  end if;
  if p_estado is null or p_estado not in ('llegada','no_asistio') then
    raise exception 'Estado no permitido sin un resultado de atención' using errcode = '22023';
  end if;
  if v_cita.estado=p_estado then return ciudadania.cita_json(v_cita); end if;
  if v_cita.estado <> 'confirmada' then
    raise exception 'La cita ya está cerrada o tiene llegada' using errcode = 'P0001';
  end if;
  select * into v_franja from ciudadania.franjas where id=v_cita.franja_id;
  if (v_franja.inicio at time zone 'America/La_Paz')::date <> ciudadania.hoy()
     or (p_estado='no_asistio' and now() < v_franja.fin) then
    raise exception 'El estado solo puede registrarse en su jornada' using errcode = 'P0001';
  end if;
  v_anterior := v_cita.estado;
  update ciudadania.citas set estado = p_estado, actualizada_en = now()
  where id = p_cita returning * into v_cita;
  insert into ciudadania.citas_historial
    (cita_id, accion, estado_anterior, estado_nuevo, actor_id)
  values (p_cita, 'atencion', v_anterior, p_estado, auth.uid());
  return ciudadania.cita_json(v_cita);
end;
$$;

create function public.cit_citas_centro(p_centro bigint, p_dia date) returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not operaciones_privadas.autorizado(p_centro) then
    raise exception 'Solo el personal asignado ve las citas del centro' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(ciudadania.cita_json(c) || jsonb_build_object('documento', c.documento)
                     order by f.inicio)
    from ciudadania.citas c
    join ciudadania.franjas f on f.id = c.franja_id
    where c.centro_id = p_centro
      and (f.inicio at time zone 'America/La_Paz')::date = p_dia
  ), '[]'::jsonb);
end;
$$;

-- Permisos ---------------------------------------------------------------------

revoke execute on all functions in schema ciudadania from public, anon, authenticated;

revoke execute on function
  public.cit_catalogo(),
  public.cit_franjas(bigint, date, date),
  public.cit_mis_citas(),
  public.cit_reservar(bigint, bigint, text, text, uuid),
  public.cit_cancelar(uuid),
  public.cit_reprogramar(uuid, bigint),
  public.cit_configurar_agenda(bigint, smallint, time, time, smallint, smallint, boolean),
  public.cit_generar_franjas(bigint, date, date),
  public.cit_suspender_franja(bigint, boolean),
  public.cit_marcar_estado(uuid, text),
  public.cit_citas_centro(bigint, date)
from public, anon;

grant execute on function
  public.cit_catalogo(),
  public.cit_franjas(bigint, date, date)
to anon, authenticated;

grant execute on function
  public.cit_mis_citas(),
  public.cit_reservar(bigint, bigint, text, text, uuid),
  public.cit_cancelar(uuid),
  public.cit_reprogramar(uuid, bigint),
  public.cit_configurar_agenda(bigint, smallint, time, time, smallint, smallint, boolean),
  public.cit_generar_franjas(bigint, date, date),
  public.cit_suspender_franja(bigint, boolean),
  public.cit_marcar_estado(uuid, text),
  public.cit_citas_centro(bigint, date)
to authenticated;

-- Fotos de directorio. El contenido en borrador permanece privado.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos-centros','fotos-centros',false,2097152,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=false;

create function public.cit_autoriza_foto(p_ruta text) returns boolean
language sql stable security definer set search_path='' as $$
  select public.regional_aal2() and exists (
    select 1 from public.centros ce
    where ce.id::text = split_part(p_ruta,'/',1)
      and position('/' in p_ruta)>0 and operaciones_privadas.autorizado(ce.id)
  )
$$;

create function public.cit_foto_publicada(p_ruta text) returns boolean
language sql stable security definer set search_path='' as $$
  select exists (
    select 1 from ciudadania.fotos_centro fo join public.centros ce on ce.id=fo.centro_id
    where fo.ruta=p_ruta and fo.publicada and btrim(fo.licencia)<>''
      and ce.abierto and ce.estado_verificacion='verificado'
      and split_part(p_ruta,'/',1)=ce.id::text
  )
$$;
revoke all on function public.cit_autoriza_foto(text),public.cit_foto_publicada(text)
  from public,anon,authenticated;
grant execute on function public.cit_autoriza_foto(text) to authenticated;
grant execute on function public.cit_foto_publicada(text) to anon,authenticated;

create policy "Fotos autorizadas de centros" on storage.objects for select to anon,authenticated
  using (bucket_id='fotos-centros' and public.cit_foto_publicada(name));
create policy "Personal de sede consulta borradores de fotos" on storage.objects for select to authenticated
  using (bucket_id='fotos-centros' and public.cit_autoriza_foto(name));
create policy "Personal de sede sube borradores de fotos" on storage.objects for insert to authenticated
  with check (bucket_id='fotos-centros' and public.cit_autoriza_foto(name) and not public.cit_foto_publicada(name));
create policy "Personal de sede edita borradores de fotos" on storage.objects for update to authenticated
  using (bucket_id='fotos-centros' and public.cit_autoriza_foto(name) and not public.cit_foto_publicada(name))
  with check (bucket_id='fotos-centros' and public.cit_autoriza_foto(name) and not public.cit_foto_publicada(name));
create policy "Personal de sede borra borradores de fotos" on storage.objects for delete to authenticated
  using (bucket_id='fotos-centros' and public.cit_autoriza_foto(name) and not public.cit_foto_publicada(name));
