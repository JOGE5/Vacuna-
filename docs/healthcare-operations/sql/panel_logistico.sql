-- Piloto UI logística. Solo entorno desechable.
begin;
create function operaciones_privadas.panel_logistico()
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.es_personal() then raise exception 'No autorizado' using errcode='42501'; end if;
 return jsonb_build_object(
 'sedes',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'nombre',c.nombre) order by c.nombre)
 from public.centros c where operaciones_privadas.autorizado(c.id)),'[]'::jsonb),
 'productos',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'vacuna_id',p.vacuna_id,
 'nombre',p.nombre_comercial,'fabricante',p.fabricante,'presentacion',p.presentacion) order by p.id)
 from operaciones_privadas.productos p where p.estado='Aprobado'),'[]'::jsonb),
 'solicitudes',coalesce((select jsonb_agg(to_jsonb(q) order by q.creado_en desc,q.id)
 from (select s.id,s.centro_id,c.nombre as centro,s.producto_id,p.nombre_comercial as producto,
 s.estado,s.solicitadas,s.aprobadas,s.despachadas,s.creado_en,
 (select coalesce(sum(r.aceptadas::bigint+r.retenidas+r.rechazadas),0)
 from operaciones_privadas.recepciones r where r.solicitud_id=s.id) as recibidas
 from operaciones_privadas.solicitudes_reposicion s join public.centros c on c.id=s.centro_id
 join operaciones_privadas.productos p on p.id=s.producto_id
 where operaciones_privadas.autorizado(s.centro_id)
 order by s.creado_en desc,s.id limit 100) q),'[]'::jsonb),
 'lotes',coalesce((select jsonb_agg(to_jsonb(q) order by q.vence,q.id)
 from (select l.id,l.centro_id,l.producto_id,l.codigo,l.vence,l.cantidad,l.estado_operativo,
 c.nombre as centro,v.nombre as vacuna
 from public.lotes l join public.centros c on c.id=l.centro_id
 join public.vacunas v on v.id=l.vacuna_id
 where operaciones_privadas.autorizado(l.centro_id)
 order by l.vence,l.id limit 100) q),'[]'::jsonb),
 'indicadores',jsonb_build_object(
 'vacunaciones_hoy',(select count(*) from public.vacunaciones v where
 operaciones_privadas.autorizado(v.centro_id) and v.fecha=(now() at time zone 'America/La_Paz')::date),
 'lotes_agotados',(select count(*) from public.lotes l where operaciones_privadas.autorizado(l.centro_id) and l.cantidad=0),
 'lotes_pendientes',(select count(*) from public.lotes l where operaciones_privadas.autorizado(l.centro_id) and l.estado_operativo='Pendiente'),
 'reposiciones_abiertas',(select count(*) from operaciones_privadas.solicitudes_reposicion s where operaciones_privadas.autorizado(s.centro_id)
 and s.estado not in ('Recibida','Rechazada'))));
end $$;
create function public.sal_panel_logistico()
returns jsonb language sql stable security invoker set search_path='' as $$
 select operaciones_privadas.panel_logistico()
$$;
-- Referencia operativa estable (por actor y solicitud), no contiene datos
-- personales. MD5 se utiliza únicamente para derivar un identificador UUID,
-- no para autenticación o seguridad criptográfica.
create function operaciones_privadas.reposicion_referencia(
 p_accion text,p_referencia text,p_solicitud uuid default null,p_datos jsonb default '{}'::jsonb
) returns jsonb language plpgsql security invoker set search_path='' as $$
declare k uuid; ref text:=btrim(p_referencia);
begin
 if auth.uid() is null or ref is null or length(ref) not between 4 and 80 then
 raise exception 'Referencia obligatoria de 4 a 80 caracteres'; end if;
 if p_accion='solicitar' then
 k:=md5('sal-solicitud:'||auth.uid()::text||':'||ref)::uuid;
 return operaciones_privadas.reposicion('solicitar',k,p_datos);
 elsif p_accion='recibir' and p_solicitud is not null then
 k:=md5('sal-recepcion:'||p_solicitud::text||':'||ref)::uuid;
 return operaciones_privadas.reposicion('recibir',p_solicitud,p_datos||jsonb_build_object('recepcion_id',k));
 else raise exception 'Acción inválida'; end if;
end $$;
create function public.sal_reposicion_referencia(
 p_accion text,p_referencia text,p_solicitud uuid default null,p_datos jsonb default '{}'::jsonb
) returns jsonb language sql security invoker set search_path='' as $$
 select operaciones_privadas.reposicion_referencia(p_accion,p_referencia,p_solicitud,p_datos)
$$;
revoke all on function operaciones_privadas.panel_logistico(),public.sal_panel_logistico(),
 operaciones_privadas.reposicion_referencia(text,text,uuid,jsonb),
 public.sal_reposicion_referencia(text,text,uuid,jsonb) from public,anon,authenticated;
grant execute on function operaciones_privadas.panel_logistico(),public.sal_panel_logistico(),
 operaciones_privadas.reposicion_referencia(text,text,uuid,jsonb),
 public.sal_reposicion_referencia(text,text,uuid,jsonb) to authenticated;
commit;
