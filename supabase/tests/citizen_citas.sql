-- Pruebas del área ciudadana sobre la base local con datos de seed.sql.
-- Uso: psql "$DB" -v ON_ERROR_STOP=1 -f supabase/tests/citizen_citas.sql
-- Cada bloque corre en una transacción que se deshace al final.

\set QUIET on
\pset tuples_only on
\pset format unaligned

create or replace function pg_temp.falla(p_sql text, p_fragmento text)
returns void language plpgsql as $$
begin
  execute p_sql;
  raise exception 'Se esperaba un error con «%» y no hubo error: %', p_fragmento, p_sql;
exception
  when raise_exception then
    if sqlerrm like 'Se esperaba un error%' then raise; end if;
    if position(p_fragmento in sqlerrm) = 0 then
      raise exception 'Error distinto. Esperado «%», obtenido «%»', p_fragmento, sqlerrm;
    end if;
  when others then
    if position(p_fragmento in sqlerrm) = 0 then
      raise exception 'Error distinto. Esperado «%», obtenido «%»', p_fragmento, sqlerrm;
    end if;
end $$;

create or replace function pg_temp.ok(p_condicion boolean, p_prueba text)
returns text language plpgsql as $$
begin
  if p_condicion is not true then
    raise exception 'FALLÓ: %', p_prueba;
  end if;
  return p_prueba;
end $$;

create or replace function pg_temp.como(p_usuario uuid) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_usuario::text, ''), true);
  perform set_config('request.jwt.claims',
    case when p_usuario is null then '{"role":"anon"}'
         else json_build_object('sub', p_usuario, 'role', 'authenticated', 'aal','aal2')::text end, true);
end $$;

create or replace function pg_temp.franja(p_centro text, p_n integer default 0)
returns bigint language sql security definer as $$
  select f.id from ciudadania.franjas f
  join public.centros c on c.id = f.centro_id
  where c.nombre = p_centro and f.inicio > now() + interval '1 day'
  order by f.inicio offset p_n limit 1
$$;

create or replace function pg_temp.vacuna(p text) returns bigint language sql security definer as
$$ select id from public.vacunas where nombre = p $$;

grant execute on all functions in schema pg_temp to anon, authenticated;

-- Consulta pública sin cuenta -------------------------------------------------
begin;
select pg_temp.como(null);
set local role anon;
do $$
declare v jsonb := public.cit_catalogo();
begin
  if jsonb_array_length(v -> 'centros') < 4 then
    raise exception 'El catálogo debería listar los centros activos';
  end if;
  if (v -> 'centros' -> 0) ? 'documento' or v::text like '%CI 6842917%' then
    raise exception 'El catálogo expone datos personales';
  end if;
  if (select count(*) from jsonb_array_elements(v -> 'centros') c
      where c ->> 'nombre' in ('Centro San Martín','Centro Norte',
                                'Centro Sur','Centro de prueba El Alto')
        and c ->> 'estado_verificacion' = 'dato_prueba') <> 4 then
    raise exception 'Los cuatro centros sembrados para ciudadanía deben figurar como dato_prueba';
  end if;
  if exists (select 1 from jsonb_array_elements(v -> 'centros') c
             where c ->> 'estado_verificacion' = 'pendiente'
               and (c ->> 'lat' is not null or c ->> 'lng' is not null
                    or c ->> 'telefono' is not null)) then
    raise exception 'El directorio expone contacto o coordenadas sin verificar';
  end if;
end $$;
select pg_temp.ok(((select count(distinct c ->> 'municipio')
       from jsonb_array_elements(public.cit_catalogo() -> 'centros') c) = 2), 'CP-01 catálogo público con centros de ambos municipios: ok');
select pg_temp.ok(((select count(*) from public.cit_franjas(
  (select id from public.centros where nombre = 'Centro Norte'),
  current_date, current_date + 7)) > 0), 'franjas públicas: ok');
select pg_temp.falla($q$ select public.cit_reservar(1, 1, 'Ana', 'CI 1234567',
  gen_random_uuid()) $q$, 'permission denied');
select pg_temp.falla($q$ select * from ciudadania.citas $q$, 'permission denied');
select pg_temp.falla($q$ select public.cit_mis_citas() $q$, 'permission denied');
select 'CP-13 invitado sin acceso a citas: ok';
rollback;

-- Reserva, idempotencia y validaciones ---------------------------------------
begin;
select pg_temp.como('44444444-4444-4444-8444-444444444444');
set local role authenticated;
do $$
declare
  f bigint := pg_temp.franja('Centro San Martín');
  v bigint := pg_temp.vacuna('Influenza estacional');
  clave uuid := gen_random_uuid();
  a jsonb; b jsonb;
  antes integer; despues integer;
begin
  reset role;
  select reservadas into antes from ciudadania.franjas where id = f;
  set local role authenticated;
  a := public.cit_reservar(f, v, '  María  José Quispe ', 'ci 7654321', clave);
  b := public.cit_reservar(f, v, 'María José Quispe', 'CI 7654321', clave);
  if a ->> 'id' <> b ->> 'id' or not (b ->> 'repetida')::boolean then
    raise exception 'La misma clave debería devolver la misma cita';
  end if;
  if a ->> 'codigo' !~ '^VP-[A-Z2-9]{8}$' then
    raise exception 'Código visible inesperado: %', a ->> 'codigo';
  end if;
  reset role;
  select reservadas into despues from ciudadania.franjas where id = f;
  if despues <> antes + 1 then
    raise exception 'El cupo debía subir en 1 y subió en %', despues - antes;
  end if;
  if (select count(*) from ciudadania.citas where clave_idempotencia = clave) <> 1 then
    raise exception 'La repetición duplicó la cita';
  end if;
end $$;
set local role authenticated;
select 'CP-06 misma solicitud repetida no duplica: ok';

select pg_temp.falla(format($q$ select public.cit_reservar(%s, %s, 'María Quispe',
  'CI 7654321', gen_random_uuid()) $q$, pg_temp.franja('Centro San Martín', 3),
  pg_temp.vacuna('Influenza estacional')), 'Ya tienes una cita vigente');
select pg_temp.falla(format($q$ select public.cit_reservar(%s, %s, 'María Quispe',
  'CI 7654321', gen_random_uuid()) $q$, pg_temp.franja('Centro San Martín'),
  pg_temp.vacuna('Hepatitis B')), 'no está disponible');
select pg_temp.falla(format($q$ select public.cit_reservar(%s, %s, '<script>',
  'CI 7654321', gen_random_uuid()) $q$, pg_temp.franja('Centro Norte'),
  pg_temp.vacuna('COVID-19')), 'nombre');
select pg_temp.falla(format($q$ select public.cit_reservar(%s, %s, 'Ana Mamani',
  '12', gen_random_uuid()) $q$, pg_temp.franja('Centro Norte'),
  pg_temp.vacuna('COVID-19')), 'Documento inválido');
select pg_temp.falla($q$ select public.cit_reservar(-1, 1, 'Ana Mamani',
  'CI 1234567', gen_random_uuid()) $q$, 'La franja no existe');
select pg_temp.falla($q$ update ciudadania.franjas set reservadas = 0 $q$,
  'permission denied');
select pg_temp.falla($q$ select public.cit_generar_franjas(1, current_date, current_date) $q$,
  'Solo el personal');
select pg_temp.falla($q$ select public.cit_marcar_estado(gen_random_uuid(), 'atendida') $q$,
  'Solo el personal');
select 'CP-12 datos manipulados y operaciones del personal rechazados: ok';
rollback;

-- Misma clave con otros datos -------------------------------------------------
begin;
select pg_temp.como('44444444-4444-4444-8444-444444444444');
set local role authenticated;
select pg_temp.ok(public.cit_reservar(pg_temp.franja('Centro Norte'), pg_temp.vacuna('COVID-19'),
  'Rosa Choque', 'CI 1112223', '00000000-0000-4000-8000-000000000001') is not null, 'paso intermedio');
select pg_temp.falla(format($q$ select public.cit_reservar(%s, %s, 'Rosa Choque',
  'CI 9998887', '00000000-0000-4000-8000-000000000001') $q$,
  pg_temp.franja('Centro Norte'), pg_temp.vacuna('COVID-19')), 'otros datos');
select 'clave reutilizada con otros datos rechazada: ok';
rollback;

-- Último cupo, cancelación y reprogramación ---------------------------------
begin;
reset role;
update ciudadania.franjas set capacidad = 1, reservadas = 0
where id = pg_temp.franja('Centro Norte', 0);
update ciudadania.franjas set capacidad = 2, reservadas = 0
where id = pg_temp.franja('Centro Norte', 1);

select pg_temp.como('44444444-4444-4444-8444-444444444444');
set local role authenticated;
create temp table if not exists cita_a as
select (public.cit_reservar(pg_temp.franja('Centro Norte', 0), pg_temp.vacuna('COVID-19'),
  'Rosa Choque', 'CI 1112223', gen_random_uuid()) ->> 'id')::uuid as id;

select pg_temp.como('55555555-5555-4555-8555-555555555555');
select pg_temp.falla(format($q$ select public.cit_reservar(%s, %s, 'Luis Condori',
  'CI 4445556', gen_random_uuid()) $q$, pg_temp.franja('Centro Norte', 0),
  pg_temp.vacuna('COVID-19')), 'No quedan cupos');
select 'CP-05 (secuencial) el último cupo lo obtiene una sola persona: ok';

select pg_temp.falla(format($q$ select public.cit_cancelar('%s') $q$,
  (select id from cita_a)), 'La cita no existe');
select pg_temp.falla(format($q$ select public.cit_reprogramar('%s', %s) $q$,
  (select id from cita_a), pg_temp.franja('Centro Norte', 1)), 'La cita no existe');
select pg_temp.ok((jsonb_array_length(public.cit_mis_citas()) = 0), 'CP-13 otra persona no puede ver, cancelar ni mover la cita: ok');

select pg_temp.ok(public.cit_reservar(pg_temp.franja('Centro Norte', 1), pg_temp.vacuna('COVID-19'),
  'Luis Condori', 'CI 4445556', gen_random_uuid()) is not null, 'paso intermedio');
select pg_temp.como('55555555-5555-4555-8555-555555555555');
reset role;
insert into auth.users (id, email) values
  (gen_random_uuid(), 'tercero.prueba@example.com')
returning id as titular_tercero \gset
select pg_temp.como(:'titular_tercero');
set local role authenticated;
select pg_temp.ok(public.cit_reservar(pg_temp.franja('Centro Norte', 1), pg_temp.vacuna('COVID-19'),
  'Eva Ticona', 'CI 7778889', gen_random_uuid()) is not null, 'paso intermedio');

select pg_temp.como('44444444-4444-4444-8444-444444444444');
select pg_temp.falla(format($q$ select public.cit_reprogramar('%s', %s) $q$,
  (select id from cita_a), pg_temp.franja('Centro Norte', 1)), 'No quedan cupos');
reset role;
do $$
declare c ciudadania.citas;
begin
  select * into c from ciudadania.citas where id = (select id from cita_a);
  if c.franja_id <> pg_temp.franja('Centro Norte', 0) or c.estado <> 'confirmada' then
    raise exception 'La reprogramación fallida alteró la cita original';
  end if;
  if (select reservadas from ciudadania.franjas where id = c.franja_id) <> 1 then
    raise exception 'La reprogramación fallida liberó el cupo original';
  end if;
end $$;
select 'CP-09 reprogramación fallida conserva la cita original: ok';

set local role authenticated;
select pg_temp.falla(format($q$ select public.cit_reprogramar('%s', %s) $q$,
  (select id from cita_a), pg_temp.franja('Centro San Martín', 2)), 'cambiar de centro');
select pg_temp.ok((public.cit_reprogramar((select id from cita_a), pg_temp.franja('Centro Norte', 2))
  ->> 'franja_id')::bigint = pg_temp.franja('Centro Norte', 2), 'paso intermedio');
reset role;
select pg_temp.ok(((select reservadas from ciudadania.franjas where id = pg_temp.franja('Centro Norte', 0)) = 0
  and (select count(*) from ciudadania.citas_historial
       where cita_id = (select id from cita_a) and accion = 'reprogramacion') = 1), 'reprogramación correcta mueve el cupo: ok');

set local role authenticated;
select pg_temp.ok((public.cit_cancelar((select id from cita_a)) ->> 'estado') = 'cancelada', 'paso intermedio');
select pg_temp.ok((public.cit_cancelar((select id from cita_a)) ->> 'estado') = 'cancelada', 'paso intermedio');
reset role;
select pg_temp.ok(((select reservadas from ciudadania.franjas where id = pg_temp.franja('Centro Norte', 2)) = 0
  and (select count(*) from ciudadania.citas_historial
       where cita_id = (select id from cita_a)) = 3), 'CP-08 cancelar libera el cupo, es repetible y deja historial: ok');
set local role authenticated;
select pg_temp.ok(((select count(*) from jsonb_array_elements(public.cit_mis_citas()) c
       where c ->> 'estado' = 'cancelada') = 1), 'CP-07 la cita se recupera desde el servidor: ok');
rollback;

-- Franja suspendida y campaña suspendida -----------------------------------
begin;
reset role;
update ciudadania.franjas set estado = 'suspendida'
where id = pg_temp.franja('Centro Norte', 4);
update public.campanas set suspendida = true, motivo_suspension = 'Prueba'
where nombre = 'Prueba Influenza';
select pg_temp.como('44444444-4444-4444-8444-444444444444');
set local role authenticated;
select pg_temp.falla(format($q$ select public.cit_reservar(%s, %s, 'Ana Mamani',
  'CI 1234567', gen_random_uuid()) $q$, pg_temp.franja('Centro Norte', 4),
  pg_temp.vacuna('COVID-19')), 'suspendida');
select pg_temp.falla(format($q$ select public.cit_reservar(%s, %s, 'Ana Mamani',
  'CI 1234567', gen_random_uuid()) $q$, pg_temp.franja('Centro San Martín', 4),
  pg_temp.vacuna('Influenza estacional')), 'no está disponible');
select pg_temp.ok((exists (select 1 from jsonb_array_elements(public.cit_catalogo() -> 'campanas') c
              where c ->> 'nombre' = 'Prueba Influenza' and c ->> 'estado' = 'Suspendida')), 'CP-04 franja o campaña suspendida bloquea la reserva: ok');
rollback;

-- Centro abierto sin servicio de vacunación ----------------------------------
begin;
reset role;
update public.centros set ofrece_vacunacion = false where nombre = 'Centro Norte';
select pg_temp.como('44444444-4444-4444-8444-444444444444');
set local role authenticated;
select pg_temp.falla(format($q$ select public.cit_reservar(%s, %s, 'Ana Mamani',
  'CI 1234567', gen_random_uuid()) $q$, pg_temp.franja('Centro Norte', 5),
  pg_temp.vacuna('COVID-19')), 'no ofrece vacunación');
select 'CP-03 centro sin servicio de vacunación no admite reserva: ok';
rollback;

-- Relaciones por ID ------------------------------------------------------------
begin;
select pg_temp.como('44444444-4444-4444-8444-444444444444');
set local role authenticated;
create temp table cita_b as
select (public.cit_reservar(pg_temp.franja('Centro de prueba El Alto'), pg_temp.vacuna('SRP'),
  'Ana Mamani', 'CI 1234567', gen_random_uuid()) ->> 'id')::uuid as id;
reset role;
update public.centros set nombre = 'Centro renombrado' where nombre = 'Centro de prueba El Alto';
insert into public.centros (nombre, direccion, horario, lat, lng, municipio)
values ('Centro de prueba El Alto', 'Otra dirección sintética', 'Lun–Vie', -16.51, -68.17, 'El Alto');
set local role authenticated;
select pg_temp.ok(((select c ->> 'centro' from jsonb_array_elements(public.cit_mis_citas()) c
       where (c ->> 'id')::uuid = (select id from cita_b)) = 'Centro renombrado'), 'CP-11 renombrar y crear homónimo no altera la cita: ok');
rollback;

-- Personal de salud --------------------------------------------------------------
begin;
select pg_temp.como('44444444-4444-4444-8444-444444444444');
set local role authenticated;
create temp table cita_c as
select (public.cit_reservar(pg_temp.franja('Centro Norte', 6), pg_temp.vacuna('COVID-19'),
  'Ana Mamani', 'CI 1234567', gen_random_uuid()) ->> 'id')::uuid as id;
reset role;
update ciudadania.franjas
set inicio=(((now() at time zone 'America/La_Paz')::date + time '06:37:40') at time zone 'America/La_Paz'),
    fin=(((now() at time zone 'America/La_Paz')::date + time '06:49:40') at time zone 'America/La_Paz')
where id=(select franja_id from ciudadania.citas where id=(select id from cita_c));
set local role authenticated;
select pg_temp.como('11111111-1111-4111-8111-111111111111');
select pg_temp.ok((public.cit_marcar_estado((select id from cita_c), 'llegada') ->> 'estado') = 'llegada', 'llegada en sede asignada: ok');
select pg_temp.ok((public.cit_marcar_estado((select id from cita_c), 'llegada') ->> 'estado') = 'llegada', 'reintento de llegada: ok');
select pg_temp.falla(format($q$ select public.cit_marcar_estado('%s', 'atendida') $q$,
  (select id from cita_c)), 'no permitido');
select pg_temp.falla($q$ select public.cit_citas_centro(
 (select id from public.centros where nombre='Centro San Martín'), current_date) $q$, 'personal asignado');
select pg_temp.falla($q$ select public.cit_configurar_agenda(
 (select id from public.centros where nombre='Centro San Martín'), 1::smallint,
 '12:00','13:00',30::smallint,2::smallint) $q$, 'personal asignado');
select pg_temp.como('44444444-4444-4444-8444-444444444444');
select pg_temp.falla(format($q$ select public.cit_cancelar('%s') $q$,
  (select id from cita_c)), 'ya fue atendida');
select pg_temp.como('11111111-1111-4111-8111-111111111111');
select pg_temp.ok(public.cit_configurar_agenda(
  (select id from public.centros where nombre = 'Centro Sur'),
  1::smallint, '08:00', '12:00', 30::smallint, 2::smallint) > 0, 'configuración propia: ok');
select pg_temp.ok(public.cit_generar_franjas(
  (select id from public.centros where nombre = 'Centro Sur'),
  current_date, current_date + 14) > 0, 'generación propia: ok');
select pg_temp.falla($q$ select public.cit_configurar_agenda(
  (select id from public.centros where nombre = 'Centro Sur'), 1::smallint, '12:00', '08:00',
  30::smallint, 2::smallint) $q$, 'check');
select pg_temp.como('33333333-3333-4333-8333-333333333333');
select pg_temp.falla($q$ select public.cit_generar_franjas(1, current_date, current_date) $q$,
  'Solo el personal');
select 'personal registra atención y configura agenda; inactivo rechazado: ok';
rollback;

-- Restricciones de la base -------------------------------------------------------
begin;
reset role;
select pg_temp.falla($q$ update ciudadania.franjas set reservadas = capacidad + 1
  where id = (select min(id) from ciudadania.franjas) $q$, 'check');
select pg_temp.falla($q$ update ciudadania.franjas set reservadas = -1
  where id = (select min(id) from ciudadania.franjas) $q$, 'check');
select pg_temp.falla($q$ update public.centros set estado_verificacion = 'verificado'
  where nombre = 'Centro Norte' $q$, 'centros_verificado_con_fuente');
select pg_temp.falla($q$ update public.centros set lat = 120 where nombre = 'Centro Norte' $q$,
  'check');
insert into ciudadania.contenido_publico (vacuna_id, tema, titulo, contenido, fuente_url, version)
values (pg_temp.vacuna('SRP'), 'enfermedad', 'Borrador', 'Texto sin revisar',
        'https://example.org', 'v1');
select pg_temp.falla($q$ insert into ciudadania.contenido_publico
  (tema, titulo, contenido, fuente_url, version, estado)
  values ('requisitos', 'x', 'y', 'https://example.org', 'v2', 'aprobado') $q$, 'check');
select pg_temp.ok((jsonb_array_length(public.cit_catalogo() -> 'contenido') = 0), 'CP-15 contenido sin revisión no se publica: ok');
rollback;

begin;
select pg_temp.como('44444444-4444-4444-8444-444444444444');
set local role authenticated;
select pg_temp.falla($q$ insert into storage.objects (bucket_id, name)
  values ('fotos-centros', 'x.jpg') $q$, 'row-level security');
select 'CP-14 ciudadano no puede subir fotos: ok';
rollback;

select 'Todas las pruebas SQL del área ciudadana terminaron';
