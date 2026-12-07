-- Proyecciones regionales del registro sanitario. El panel escribe con sal_reposicion.
begin;
create function public.regional_bandeja()
returns table(id uuid, centro text, vacuna text, cantidad integer, estado text,
              aprobadas integer, despachadas integer, recibidas bigint)
language sql stable security definer set search_path='' as $$
  select q.id, c.nombre, p.nombre_comercial || ' · ' || p.presentacion, q.solicitadas,
         case when q.estado='Solicitada' then 'Pendiente' else q.estado end,
         q.aprobadas, q.despachadas,
         coalesce((select sum(r.aceptadas::bigint+r.retenidas+r.rechazadas)
                   from operaciones_privadas.recepciones r where r.solicitud_id=q.id),0)
  from operaciones_privadas.solicitudes_reposicion q
  join public.centros c on c.id=q.centro_id
  join operaciones_privadas.productos p on p.id=q.producto_id
  where public.regional_rol() in ('Coordinador','Responsable de sede')
    and operaciones_privadas.puede_reponer('consultar',q.centro_id)
  order by q.creado_en desc,q.id limit 100
$$;

create function public.regional_productos_reposicion(p_centro bigint)
returns table(id bigint,nombre text)
language sql stable security definer set search_path='' as $$
  select p.id,p.nombre_comercial || ' · ' || p.presentacion
  from operaciones_privadas.productos p
  where p.estado='Aprobado' and public.regional_rol()='Responsable de sede'
    and operaciones_privadas.puede_reponer('solicitar',p_centro)
  order by 2,p.id
$$;

create function public.regional_lotes_recepcion(p_id uuid)
returns table(id bigint,codigo text,vence date)
language sql stable security definer set search_path='' as $$
  select l.id,l.codigo,l.vence
  from public.lotes l
  join operaciones_privadas.solicitudes_reposicion q
    on q.centro_id=l.centro_id and q.producto_id=l.producto_id
  where q.id=p_id and q.estado in ('Despachada','Parcial')
    and public.regional_rol()='Responsable de sede'
    and operaciones_privadas.puede_reponer('recibir',q.centro_id)
    and l.estado_operativo in ('Pendiente','Habilitado')
    and operaciones_privadas.producto_aprobado(q.producto_id)
    and l.vence >= (now() at time zone 'America/La_Paz')::date
  order by l.vence,l.id
$$;

create or replace function public.regional_centros()
returns table(id bigint,nombre text,municipio text,codigo_oficial text,horario text,verificado boolean,abierto boolean)
language sql stable security definer set search_path='' as $$
  select c.id,c.nombre,c.municipio,c.codigo_oficial,c.horario,c.verificado,c.abierto
  from public.centros c
  where public.regional_rol() in ('Coordinador','Administrador','Responsable de sede')
    and public.regional_sede(c.id)
  order by c.municipio,c.nombre
$$;

revoke all on function public.regional_bandeja(),
  public.regional_productos_reposicion(bigint),public.regional_lotes_recepcion(uuid)
  from public,anon,authenticated;
grant execute on function public.regional_bandeja(),
  public.regional_productos_reposicion(bigint),public.regional_lotes_recepcion(uuid)
  to authenticated;
commit;
