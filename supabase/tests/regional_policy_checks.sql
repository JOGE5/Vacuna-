-- Ejecutar SOLO en Supabase local, después del seed y fixture_regional_local.sql.
-- Prueba transaccional por rol/JWT simulado; NO sustituye pruebas Auth HTTP reales.
begin;
-- Usar cuentas sintéticas existentes, y aislar cambios con rollback.
update public.perfiles set rol='Personal de salud', activo=true where id='33333333-3333-4333-8333-333333333333';
insert into operaciones_privadas.personal_sede(perfil_id,centro_id) select '33333333-3333-4333-8333-333333333333',id from public.centros where codigo_oficial='TEST-LP-01' on conflict do nothing;
set local role anon;
do $$ begin
  begin perform public.regional_dashboard(); raise exception 'FALLO: anon autorizado'; exception when insufficient_privilege then null; end;
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"74444444-4444-4444-8444-444444444444","role":"authenticated","aal":"aal1"}',true);
do $$ declare n bigint; begin
  select jsonb_array_length(public.regional_dashboard('La Paz')->'sedes') into n;
  if n<>1 then raise exception 'FALLO filtro La Paz: %',n; end if;
  if (select count(*) from public.regional_cuentas())<>0 then raise exception 'FALLO coordinación ve cuentas'; end if;
  begin perform public.sal_reposicion('aprobar',(select id from public.regional_bandeja() limit 1),'{"cantidad":25,"motivo":"prueba"}'); raise exception 'FALLO AAL1'; exception when insufficient_privilege then null; end;
  if (select count(*) from public.pacientes)<>0 then raise exception 'FALLO datos clínicos para coordinación'; end if;
end $$;
select set_config('request.jwt.claims','{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated","aal":"aal1"}',true);
do $$ begin
  if exists(select 1 from public.regional_centros()) then raise exception 'FALLO personal ve panel regional'; end if;
  begin perform public.regional_dashboard(); raise exception 'FALLO personal autorizado'; exception when insufficient_privilege then null; end;
  begin update public.perfiles set rol='Administrador' where id=auth.uid(); raise exception 'FALLO escalada'; exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims','{"sub":"22222222-2222-4222-8222-222222222222","role":"authenticated","aal":"aal2"}',true);
do $$ begin
  begin perform public.regional_dashboard(); raise exception 'FALLO administrador ve agregados clínicos'; exception when insufficient_privilege then null; end;
  perform public.regional_desactivar('33333333-3333-4333-8333-333333333333','Prueba sintética');
  begin perform public.regional_desactivar(auth.uid(),'Prueba sintética'); raise exception 'FALLO autobaja'; exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims','{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated","aal":"aal1"}',true);
do $$ begin
  if public.regional_rol() is not null or public.es_personal() then raise exception 'FALLO token previo conserva privilegios'; end if;
end $$;
reset role;
rollback;
