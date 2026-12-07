-- La cita referencia resultados de Operación. No registra dosis ni stock por su cuenta.
begin;
alter table ciudadania.citas
  add column atencion_id uuid unique references operaciones_privadas.atenciones(id);
alter table operaciones_privadas.borradores_vacunacion
  add column cita_id uuid references ciudadania.citas(id);
create unique index borrador_activo_por_cita
  on operaciones_privadas.borradores_vacunacion(cita_id)
  where cita_id is not null and estado in ('pendiente','confirmado');

create function ciudadania.exigir_paciente(p_cita ciudadania.citas, p_paciente bigint)
returns void language plpgsql stable security definer set search_path='' as $$
begin
  if not operaciones_privadas.paciente_autorizado(p_paciente,p_cita.centro_id) or not exists (
    select 1 from public.pacientes p where p.id=p_paciente
      and replace(ciudadania.normalizar_documento(p.documento),' ','') =
          replace(p_cita.documento,' ','')
  ) then
    raise exception 'La identidad de la cita requiere verificación en la sede' using errcode='42501';
  end if;
end $$;

create function public.sal_preparar_cita(
  p_cita uuid,p_id uuid,p_paciente bigint,p_campana bigint,p_lote bigint,p_dosis text
) returns jsonb language plpgsql security definer set search_path='' as $$
declare c ciudadania.citas; borrador jsonb;
begin
  -- La confirmación toma el mismo bloqueo por actor antes de tocar la cita.
  perform pg_advisory_xact_lock(hashtextextended('sal-borrador:'||auth.uid()::text,0));
  select * into c from ciudadania.citas where id=p_cita for update;
  if not found or not operaciones_privadas.autorizado(c.centro_id) then
    raise exception 'Cita fuera del alcance' using errcode='42501';
  end if;
  if c.estado <> 'llegada' or c.campana_id is distinct from p_campana then
    raise exception 'La cita requiere llegada y campaña coincidente' using errcode='22023';
  end if;
  perform ciudadania.exigir_paciente(c,p_paciente);
  borrador := operaciones_privadas.piloto_borrador('preparar',p_id,p_paciente,p_campana,p_lote,p_dosis);
  update operaciones_privadas.borradores_vacunacion set cita_id=p_cita
  where id=p_id and actor_id=auth.uid() and estado='pendiente'
    and (cita_id is null or cita_id=p_cita);
  if not found then raise exception 'El borrador corresponde a otra cita' using errcode='23505'; end if;
  return borrador;
end $$;

create function ciudadania.cerrar_por_vacunacion()
returns trigger language plpgsql security definer set search_path='' as $$
declare c ciudadania.citas; v public.vacunaciones;
begin
  select * into v from public.vacunaciones where id=new.vacunacion_id;
  if exists(select 1 from public.campanas where id=v.campana_id and suspendida) then
    raise exception 'La campaña está suspendida' using errcode='22023';
  end if;
  select cita.* into c
    from operaciones_privadas.borradores_vacunacion b
    join ciudadania.citas cita on cita.id=b.cita_id
    where b.id=new.clave and b.actor_id=new.actor_id
    for update of cita;
  if not found then return new; end if;
  if c.estado <> 'llegada' or c.centro_id<>v.centro_id or c.vacuna_id<>v.vacuna_id
     or c.campana_id is distinct from v.campana_id then
    raise exception 'La confirmación no corresponde a la cita' using errcode='22023';
  end if;
  perform ciudadania.exigir_paciente(c,v.paciente_id);
  update ciudadania.citas set estado='atendida',atencion_id=(new.solicitud->>'atencion')::uuid,
    actualizada_en=now() where id=c.id;
  insert into ciudadania.citas_historial(cita_id,accion,estado_anterior,estado_nuevo,actor_id)
  values(c.id,'vacunacion_confirmada','llegada','atendida',new.actor_id);
  return new;
end $$;
create trigger confirmar_cita_con_vacunacion
after insert on operaciones_privadas.operaciones_vacunacion
for each row execute function ciudadania.cerrar_por_vacunacion();

create function public.sal_no_vacunacion_cita(p_cita uuid,p_paciente bigint,p_motivo bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
declare c ciudadania.citas; r jsonb; clave uuid;
begin
  select * into c from ciudadania.citas where id=p_cita for update;
  if not found or not operaciones_privadas.autorizado(c.centro_id) then
    raise exception 'Cita fuera del alcance' using errcode='42501';
  end if;
  if c.estado not in ('llegada','no_vacunado') then
    raise exception 'La cita requiere llegada' using errcode='22023';
  end if;
  perform ciudadania.exigir_paciente(c,p_paciente);
  clave:=md5('sal-no-vacuna-cita:'||p_cita::text)::uuid;
  r:=operaciones_privadas.no_vacunar(clave,p_paciente,c.centro_id,p_motivo);
  if c.estado='llegada' then
    update ciudadania.citas set estado='no_vacunado',atencion_id=clave,actualizada_en=now() where id=p_cita;
    insert into ciudadania.citas_historial(cita_id,accion,estado_anterior,estado_nuevo,actor_id)
    values(p_cita,'no_vacunacion_confirmada','llegada','no_vacunado',auth.uid());
  end if;
  return r;
end $$;

create function public.sal_agenda_sedes()
returns table (id bigint,nombre text)
language sql stable security definer set search_path='' as $$
  select c.id,c.nombre from public.centros c
  where c.abierto and operaciones_privadas.autorizado(c.id)
  order by c.nombre,c.id
$$;

create function public.sal_agenda_vacunas()
returns table (id bigint,nombre text)
language sql stable security invoker set search_path='' as $$
  select v.id,v.nombre from public.vacunas v where public.es_personal() order by v.nombre
$$;

create function public.sal_guardar_campana(
 p_id bigint,p_centro bigint,p_vacuna bigint,p_nombre text,p_desde date,p_hasta date,
 p_meta integer,p_publico text,p_suspendida boolean default false
) returns bigint language plpgsql security definer set search_path='' as $$
declare c public.campanas; resultado bigint; estado_nuevo text;
begin
  if not operaciones_privadas.autorizado(p_centro) or not public.regional_aal2() then
    raise exception 'Campañas requieren sede asignada y MFA' using errcode='42501';
  end if;
  if not exists(select 1 from public.centros where id=p_centro and abierto)
     or p_vacuna is null or p_nombre is null or char_length(btrim(p_nombre)) not between 3 and 120
     or p_desde is null or p_hasta is null or p_hasta<p_desde or p_meta is null or p_meta<1
     or p_publico is null or char_length(btrim(p_publico)) not between 3 and 250 or p_suspendida is null then
    raise exception 'Datos de campaña inválidos' using errcode='22023';
  end if;
  estado_nuevo:=case when ciudadania.hoy()<p_desde then 'Próxima'
                     when ciudadania.hoy()>p_hasta then 'Finalizada' else 'Activa' end;
  if p_id is null then
    insert into public.campanas(centro_id,vacuna_id,nombre,fecha_inicio,fecha_fin,meta,
      poblacion_objetivo,responsable_id,estado,suspendida)
    values(p_centro,p_vacuna,btrim(p_nombre),p_desde,p_hasta,p_meta,
      btrim(p_publico),auth.uid(),estado_nuevo,p_suspendida)
    returning id into resultado;
    return resultado;
  end if;
  select * into c from public.campanas where id=p_id and centro_id=p_centro for update;
  if not found then raise exception 'Campaña fuera del alcance' using errcode='42501'; end if;
  if (c.aplicadas>0 and p_vacuna<>c.vacuna_id) or p_meta<c.aplicadas then
    raise exception 'El cambio es incompatible con el historial' using errcode='22023';
  end if;
  if (p_suspendida or p_vacuna<>c.vacuna_id or p_desde>c.fecha_inicio or p_hasta<c.fecha_fin)
     and exists (select 1 from ciudadania.citas where campana_id=p_id and estado in ('confirmada','llegada')) then
    raise exception 'La campaña tiene citas vigentes. Reprograma antes de modificarla' using errcode='P0001';
  end if;
  update public.campanas set vacuna_id=p_vacuna,nombre=btrim(p_nombre),fecha_inicio=p_desde,
    fecha_fin=p_hasta,meta=p_meta,poblacion_objetivo=btrim(p_publico),estado=estado_nuevo,
    suspendida=p_suspendida where id=p_id;
  return p_id;
end $$;

revoke all on function ciudadania.exigir_paciente(ciudadania.citas,bigint),
 ciudadania.cerrar_por_vacunacion(),
 public.sal_preparar_cita(uuid,uuid,bigint,bigint,bigint,text),
 public.sal_no_vacunacion_cita(uuid,bigint,bigint),public.sal_agenda_sedes(),public.sal_agenda_vacunas(),
 public.sal_guardar_campana(bigint,bigint,bigint,text,date,date,integer,text,boolean)
 from public,anon,authenticated;
grant execute on function public.sal_preparar_cita(uuid,uuid,bigint,bigint,bigint,text),
 public.sal_no_vacunacion_cita(uuid,bigint,bigint),public.sal_agenda_sedes(),public.sal_agenda_vacunas(),
 public.sal_guardar_campana(bigint,bigint,bigint,text,date,date,integer,text,boolean)
 to authenticated;
commit;
