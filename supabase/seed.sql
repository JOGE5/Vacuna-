-- Datos de demostración: los mismos de app/lib/core/app_store.dart. Se cargan
-- con `npx supabase db reset` (o al primer `npx supabase start`).

-- Cuentas del personal con las credenciales locales de la app
-- (app/lib/core/auth_service.dart). El trigger al_crear_usuario crea su perfil.
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change, email_change_token_new,
  email_change_token_current, phone_change, phone_change_token,
  reauthentication_token
)
select
  '00000000-0000-0000-0000-000000000000', u.id::uuid, 'authenticated',
  'authenticated', u.correo, extensions.crypt(u.clave, extensions.gen_salt('bf')),
  now(), '{"provider":"email","providers":["email"]}',
  jsonb_build_object('nombre', u.nombre), now(), now(),
  '', '', '', '', '', '', '', ''
from (values
  ('11111111-1111-4111-8111-111111111111', 'ana.torres@example.com', 'salud123', 'Ana Torres'),
  ('22222222-2222-4222-8222-222222222222', 'carlos.rojas@example.com', 'admin123', 'Carlos Rojas'),
  ('33333333-3333-4333-8333-333333333333', 'elena.vargas@example.com', 'salud123', 'Elena Vargas')
) as u(id, correo, clave, nombre);

insert into auth.identities (
  provider_id, user_id, identity_data, provider, last_sign_in_at, created_at,
  updated_at
)
select
  id::text, id,
  jsonb_build_object('sub', id::text, 'email', email, 'email_verified', true),
  'email', now(), now(), now()
from auth.users
where id in (
  '11111111-1111-4111-8111-111111111111',
  '22222222-2222-4222-8222-222222222222',
  '33333333-3333-4333-8333-333333333333'
);

update public.perfiles set rol = 'Personal de salud'
where id = '11111111-1111-4111-8111-111111111111';
update public.perfiles set rol = 'Administrador'
where id = '22222222-2222-4222-8222-222222222222';
update public.perfiles set rol = 'Personal de salud', activo = false
where id = '33333333-3333-4333-8333-333333333333';

insert into public.vacunas (nombre) values
  ('Influenza estacional'), ('COVID-19'), ('SRP'), ('Hepatitis B');

-- Coordenadas aproximadas en La Paz.
insert into public.centros (nombre, direccion, horario, abierto, lat, lng) values
  ('Centro San Martín', 'Av. Arce 1250, La Paz', 'Lun–Vie · 08:00–17:00', true, -16.5095, -68.1255),
  ('Centro Norte', 'Av. Busch 740, La Paz', 'Lun–Sáb · 09:00–16:00', true, -16.4960, -68.1195),
  ('Centro Sur', 'Calle 21 de Calacoto 88, La Paz', 'Lun–Vie · 08:00–15:00', false, -16.5415, -68.0775);

insert into public.campanas (
  nombre, descripcion, vacuna_id, poblacion_objetivo, centro_id,
  responsable_id, estado, fecha_inicio, fecha_fin, meta, aplicadas
)
select c.nombre, c.descripcion, v.id, c.poblacion, ce.id,
  '11111111-1111-4111-8111-111111111111', c.estado, c.inicio::date,
  c.fin::date, c.meta, c.aplicadas
from (values
  ('Campaña Influenza 2026', 'Protección para personas mayores durante la temporada 2026',
   'Influenza estacional', 'Personas mayores de 60 años', 'Centro San Martín',
   'Activa', '2026-10-06', '2026-10-30', 800, 486),
  ('Refuerzo infantil', '', 'SRP', 'Niñas y niños de 1 a 5 años', 'Centro Norte',
   'Próxima', '2026-10-18', '2026-10-25', 320, 0),
  ('Semana de la Hepatitis', '', 'Hepatitis B', 'Personas mayores de 60 años', 'Centro Sur',
   'Finalizada', '2026-09-01', '2026-09-07', 800, 486)
) as c(nombre, descripcion, vacuna, poblacion, centro, estado, inicio, fin, meta, aplicadas)
join public.vacunas v on v.nombre = c.vacuna
join public.centros ce on ce.nombre = c.centro;

insert into public.pacientes (
  nombres, apellidos, documento, fecha_nacimiento, sexo, telefono, direccion,
  contacto_emergencia
) values
  ('Lucía', 'Mendoza Rojas', 'CI 6842917', '1998-03-12', 'Femenino', '+591 712 458 90',
   'Av. Los Pinos 245, La Paz', 'Carlos Mendoza · +591 765 230 11'),
  ('Juan Pablo', 'Martínez', 'CI 7538204', '1990-06-03', 'Masculino', '', '', ''),
  ('Ana Sofía', 'Álvarez', 'CI 8125590', '2000-02-05', 'Femenino', '', '', '');

insert into public.lotes (codigo, vacuna_id, centro_id, cantidad, vence)
select l.codigo, v.id, ce.id, l.cantidad, l.vence::date
from (values
  ('INF-2601', 'Influenza estacional', 'Centro San Martín', 420, '2026-11-30'),
  ('COV-2603', 'COVID-19', 'Centro Norte', 680, '2026-12-15'),
  ('SRP-2602', 'SRP', 'Centro Sur', 148, '2026-10-28')
) as l(codigo, vacuna, centro, cantidad, vence)
join public.vacunas v on v.nombre = l.vacuna
join public.centros ce on ce.nombre = l.centro;

-- Historial de Lucía. COV-2511 es un lote anterior que ya no está en inventario.
insert into public.vacunaciones (
  paciente_id, vacuna_id, dosis, lote_codigo, lote_id, centro_id,
  responsable_id, fecha
)
select p.id, v.id, h.dosis, h.lote, l.id, ce.id,
  '11111111-1111-4111-8111-111111111111', h.fecha::date
from (values
  ('Influenza estacional', 'Dosis 1', 'INF-2601', 'Centro San Martín', '2026-04-15'),
  ('COVID-19', 'Dosis de refuerzo', 'COV-2511', 'Centro Norte', '2025-11-08')
) as h(vacuna, dosis, lote, centro, fecha)
join public.pacientes p on p.documento = 'CI 6842917'
join public.vacunas v on v.nombre = h.vacuna
join public.centros ce on ce.nombre = h.centro
left join public.lotes l on l.codigo = h.lote;

-- Experiencia ciudadana: datos sintéticos de prueba (estado_verificacion = 'dato_prueba').
-- No representan establecimientos reales ni su oferta de vacunación.

update public.centros
set municipio = 'La Paz', zona = 'Dato de prueba', ofrece_vacunacion = true,
    estado_verificacion = 'dato_prueba', telefono = '+591 2 000 0000'
where nombre in ('Centro San Martín', 'Centro Norte', 'Centro Sur');

insert into public.centros (
  nombre, direccion, horario, abierto, lat, lng, municipio, zona, telefono,
  estado_verificacion, ofrece_vacunacion
) values (
  'Centro de prueba El Alto', 'Dirección sintética, El Alto', 'Lun–Vie · 08:00–16:00',
  true, -16.5047, -68.1633, 'El Alto', 'Dato de prueba', '+591 2 000 0001',
  'dato_prueba', true
);

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change, email_change_token_new,
  email_change_token_current, phone_change, phone_change_token,
  reauthentication_token
)
select
  '00000000-0000-0000-0000-000000000000', u.id::uuid, 'authenticated',
  'authenticated', u.correo, extensions.crypt(u.clave, extensions.gen_salt('bf')),
  now(), '{"provider":"email","providers":["email"]}',
  jsonb_build_object('nombre', u.nombre), now(), now(),
  '', '', '', '', '', '', '', ''
from (values
  ('44444444-4444-4444-8444-444444444444', 'ciudadana.prueba@example.com', 'ciudadano123', 'Ciudadana Prueba'),
  ('55555555-5555-4555-8555-555555555555', 'ciudadano.prueba@example.com', 'ciudadano123', 'Ciudadano Prueba')
) as u(id, correo, clave, nombre);

insert into auth.identities (
  provider_id, user_id, identity_data, provider, last_sign_in_at, created_at,
  updated_at
)
select
  id::text, id,
  jsonb_build_object('sub', id::text, 'email', email, 'email_verified', true),
  'email', now(), now(), now()
from auth.users
where id in (
  '44444444-4444-4444-8444-444444444444',
  '55555555-5555-4555-8555-555555555555'
);

insert into public.campanas (
  nombre, descripcion, vacuna_id, poblacion_objetivo, centro_id,
  responsable_id, estado, fecha_inicio, fecha_fin, meta, aplicadas
)
select c.nombre, 'Campaña sintética para pruebas', v.id, c.poblacion, ce.id,
  '11111111-1111-4111-8111-111111111111', 'Activa',
  current_date - 3, current_date + c.dias, 500, 0
from (values
  ('Prueba Influenza', 'Influenza estacional', 'Personas mayores de 60 años', 'Centro San Martín', 30),
  ('Prueba COVID-19', 'COVID-19', 'Personas de 18 años o más', 'Centro Norte', 30),
  ('Prueba SRP El Alto', 'SRP', 'Niñas y niños de 1 a 5 años', 'Centro de prueba El Alto', 30)
) as c(nombre, vacuna, poblacion, centro, dias)
join public.vacunas v on v.nombre = c.vacuna
join public.centros ce on ce.nombre = c.centro;

insert into operaciones_privadas.productos(
 vacuna_id,nombre_comercial,fabricante,presentacion,fuente,estado,revisor_id,revisado_en
)
select v.id,'TEST '||v.nombre,'TEST no clínico','Presentación sintética','Semilla local',
'Aprobado','11111111-1111-4111-8111-111111111111',now()
from public.vacunas v where v.nombre in ('Influenza estacional','COVID-19','SRP');

insert into public.lotes (codigo, vacuna_id, centro_id, cantidad, vence,producto_id,
  estado_operativo,habilitado_por,habilitado_en)
select l.codigo, v.id, ce.id, 200, current_date + 90,p.id,
  'Habilitado','11111111-1111-4111-8111-111111111111',now()
from (values
  ('PRU-INF-01', 'Influenza estacional', 'Centro San Martín'),
  ('PRU-COV-01', 'COVID-19', 'Centro Norte'),
  ('PRU-SRP-01', 'SRP', 'Centro de prueba El Alto')
) as l(codigo, vacuna, centro)
join public.vacunas v on v.nombre = l.vacuna
join operaciones_privadas.productos p on p.vacuna_id=v.id and p.nombre_comercial='TEST '||v.nombre
join public.centros ce on ce.nombre = l.centro;

insert into ciudadania.agendas (centro_id, dia_semana, apertura, cierre, duracion_min, capacidad)
select ce.id, d.dia, a.apertura::time, a.cierre::time, 30, a.capacidad
from (values
  ('Centro San Martín', '08:00', '17:00', 4),
  ('Centro Norte', '09:00', '16:00', 3),
  ('Centro de prueba El Alto', '08:00', '16:00', 5)
) as a(centro, apertura, cierre, capacidad)
join public.centros ce on ce.nombre = a.centro
cross join generate_series(1, 5) as d(dia);

select ciudadania.generar_franjas(ce.id, current_date, current_date + 21)
from public.centros ce
where ce.nombre in ('Centro San Martín', 'Centro Norte', 'Centro de prueba El Alto');

-- Ana opera Norte y Sur en las pruebas de agenda. San Martín y El Alto se
-- mantienen fuera de su asignación para probar el aislamiento.
insert into operaciones_privadas.personal_sede(perfil_id,centro_id)
select '11111111-1111-4111-8111-111111111111',id from public.centros
where nombre in ('Centro Norte','Centro Sur');
