-- SOLO tras supabase start/reset local. Usa cuentas de demostración ya existentes.
-- No ejecutar en producción. Ejecutar como postgres del contenedor local.
begin;
-- Datos ficticios inequívocos; no modificar los centros de la app original.
insert into public.centros(nombre,direccion,horario,lat,lng,municipio,codigo_oficial,verificado)
values ('PRUEBA Regional LP','Dirección ficticia','Lun-Vie',-16.5,-68.15,'La Paz','TEST-LP-01',true),
       ('PRUEBA Regional EA','Dirección ficticia','Lun-Vie',-16.5,-68.2,'El Alto','TEST-EA-01',true)
on conflict(nombre) do nothing;
-- Ana se utiliza como coordinadora sintética; Carlos como administrador de identidades.
update public.perfiles set rol='Coordinador', activo=true where id='11111111-1111-4111-8111-111111111111';
insert into public.regional_membresias(perfil_id,centro_id)
select p.id,c.id from public.perfiles p cross join public.centros c
where p.id in ('11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222') and c.codigo_oficial in ('TEST-LP-01','TEST-EA-01') on conflict do nothing;
insert into public.regional_solicitudes(centro_id,vacuna_id,cantidad,creado_por)
select c.id,v.id,25,'11111111-1111-4111-8111-111111111111'::uuid from public.centros c cross join public.vacunas v
where c.codigo_oficial='TEST-LP-01' and v.nombre='Influenza estacional'
and not exists(select 1 from public.regional_solicitudes q where q.centro_id=c.id and q.vacuna_id=v.id);
insert into public.regional_alertas(centro_id,tipo)
select id,'PRUEBA: actualización pendiente' from public.centros c where codigo_oficial='TEST-EA-01'
and not exists(select 1 from public.regional_alertas a where a.centro_id=c.id);
commit;
