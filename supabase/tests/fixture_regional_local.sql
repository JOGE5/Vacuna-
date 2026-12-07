-- Exclusivamente Supabase local. Toma el producto y la sede sintéticos de SAL.
begin;
create temporary table regional_accounts (
  id uuid, correo text, nombre text, rol text
);
insert into regional_accounts values
 ('74444444-4444-4444-8444-444444444444','test.coordinacion@example.com','TEST Coordinación','Coordinador'),
 ('75555555-5555-4555-8555-555555555555','test.responsable@example.com','TEST Responsable','Responsable de sede'),
 ('66666666-6666-4666-8666-666666666666','test.ciudadania@example.com','TEST Ciudadanía','Ciudadano');
insert into auth.users (
  instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at,
  confirmation_token,recovery_token,email_change,email_change_token_new,
  email_change_token_current,phone_change,phone_change_token,reauthentication_token
)
select '00000000-0000-0000-0000-000000000000', id, 'authenticated', 'authenticated',
  correo, extensions.crypt('SoloLocal123!', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}',jsonb_build_object('nombre',nombre),
  now(),now(),'','','','','','','',''
from regional_accounts;
insert into auth.identities(provider_id,user_id,identity_data,provider,last_sign_in_at,created_at,updated_at)
select id::text,id,jsonb_build_object('sub',id::text,'email',correo,'email_verified',true),
  'email',now(),now(),now() from regional_accounts;
update public.perfiles p set rol=a.rol from regional_accounts a where p.id=a.id;

update public.centros set municipio='La Paz',codigo_oficial='TEST-LP-01',verificado=true
where nombre='TEST PILOTO - SEDE SINTÉTICA';
insert into public.centros(nombre,direccion,horario,lat,lng,municipio,codigo_oficial,verificado)
values('PRUEBA Regional EA','Dirección ficticia','Lun-Vie',0,0,'El Alto','TEST-EA-01',true);
insert into operaciones_privadas.personal_sede(perfil_id,centro_id)
select p.id,c.id from public.perfiles p cross join public.centros c
where (p.id in ('74444444-4444-4444-8444-444444444444','22222222-2222-4222-8222-222222222222')
       and c.codigo_oficial in ('TEST-LP-01','TEST-EA-01'))
   or (p.id='75555555-5555-4555-8555-555555555555' and c.codigo_oficial='TEST-LP-01')
on conflict do nothing;
insert into operaciones_privadas.solicitudes_reposicion(id,centro_id,producto_id,solicitante_id,solicitadas)
select '74f2c402-ada3-4ebf-9ead-69cab29a6c90',c.id,p.id,
  '75555555-5555-4555-8555-555555555555',25
from public.centros c cross join operaciones_privadas.productos p
where c.codigo_oficial='TEST-LP-01' and p.nombre_comercial='TEST PRODUCTO';
insert into public.regional_alertas(centro_id,tipo)
select id,'PRUEBA: actualización pendiente' from public.centros where codigo_oficial='TEST-EA-01';
commit;
