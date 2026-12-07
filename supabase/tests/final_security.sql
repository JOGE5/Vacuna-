-- Solo sobre la base desechable, después de citizen_final_http.py. Reversión total al terminar.
begin;
create temporary table final_scope (key text primary key, id bigint);
insert into final_scope
select 'own',id from public.centros where nombre='Centro Norte'
union all select 'foreign',id from public.centros where nombre='Centro de prueba El Alto';
grant select on final_scope to authenticated,anon;

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated","aal":"aal2"}',true);
do $$
begin
  if not public.cit_autoriza_foto((select id from final_scope where key='own')||'/test.webp')
     or public.cit_autoriza_foto((select id from final_scope where key='foreign')||'/test.webp') then
    raise exception 'Permiso Storage incorrecto';
  end if;
  insert into storage.objects(bucket_id,name)
  values('fotos-centros',(select id from final_scope where key='own')||'/test.webp');
  begin
    insert into storage.objects(bucket_id,name)
    values('fotos-centros',(select id from final_scope where key='foreign')||'/test.webp');
    raise exception 'Storage permite escribir en una sede ajena';
  exception when insufficient_privilege then null;
  end;
end $$;

reset role;
do $$
begin
  if (select public from storage.buckets where id='fotos-centros') is distinct from false then
    raise exception 'El bucket de fotos debe ser privado';
  end if;
end $$;
set local role anon;
do $$
begin
  if exists (select 1 from storage.objects where bucket_id='fotos-centros')
     or public.cit_foto_publicada((select id from final_scope where key='own')||'/test.webp') then
    raise exception 'El borrador fotográfico quedó expuesto';
  end if;
end $$;

reset role;
update public.centros set verificado=true,municipio='La Paz'
where id=(select id from final_scope where key='own');

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"74444444-4444-4444-8444-444444444444","role":"authenticated","aal":"aal2"}',true);
do $$
begin
  begin
    perform public.regional_dashboard(p_centro=>(select id from final_scope where key='own'));
    raise exception 'Coordinación puede leer agregados de sede sin asignar';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
insert into operaciones_privadas.personal_sede(perfil_id,centro_id)
select '74444444-4444-4444-8444-444444444444',id from final_scope where key='own';
set local role authenticated;
do $$
declare result jsonb;
begin
  result:=public.regional_dashboard(p_centro=>(select id from final_scope where key='own'));
  if result->>'citas' is distinct from '1' or result->>'llegadas' is distinct from '1'
     or result->'sedes'->0->>'dosis_registradas' is distinct from '1' then
    raise exception 'La proyección regional no coincide con la cita y vacunación confirmadas';
  end if;
end $$;
reset role;
rollback;
select 'Storage privado y regional con una cita, una llegada y una dosis bajo asignacion: OK';
