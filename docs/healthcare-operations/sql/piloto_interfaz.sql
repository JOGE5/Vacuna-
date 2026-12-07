-- Candidato de interfaz SAL-01: ejecutar SOLO en base local sintética.
-- Requiere operacion_vacunacion_candidata.sql.
begin;
create table operaciones_privadas.borradores_vacunacion (
  id uuid primary key,
  actor_id uuid not null references public.perfiles(id),
  centro_id bigint not null references public.centros(id),
  paciente_id bigint not null references public.pacientes(id),
  campana_id bigint not null references public.campanas(id),
  lote_id bigint not null references public.lotes(id),
  dosis text not null check (dosis in ('Dosis 1','Dosis 2','Dosis de refuerzo')),
  fecha date not null,
  estado text not null default 'pendiente' check (estado in ('pendiente','confirmado','reconocido','descartado')),
  respuesta jsonb,
  creado_en timestamptz not null default now(),
  check ((estado in ('confirmado','reconocido')) = (respuesta is not null))
);
create unique index borrador_unico_actor on operaciones_privadas.borradores_vacunacion(actor_id)
 where estado in ('pendiente','confirmado');
alter table operaciones_privadas.borradores_vacunacion enable row level security;
revoke all on operaciones_privadas.borradores_vacunacion from public,anon,authenticated;

-- Consulta mínima por sede y documento exacto, sin descargar todo el padrón.
create function operaciones_privadas.piloto_contexto(p_documento text default null,p_centro bigint default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_hoy date := (now() at time zone 'America/La_Paz')::date;
begin
  if not public.es_personal() then raise exception 'No autorizado' using errcode='42501'; end if;
  if p_documento is not null then
    if p_centro is null or not operaciones_privadas.autorizado(p_centro) then
      raise exception 'Sede no autorizada' using errcode='42501';
    end if;
    if char_length(btrim(p_documento)) not between 5 and 25 then
      raise exception 'Documento inválido';
    end if;
    return (select jsonb_build_object('paciente_id',p.id,'nombre',p.nombres||' '||p.apellidos)
      from public.pacientes p
      where operaciones_privadas.paciente_autorizado(p.id,p_centro)
      and lower(replace(p.documento,' ',''))=lower(replace(btrim(p_documento),' ','')));
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
    'id',c.id,'nombre',c.nombre,'centro_id',c.centro_id,'centro',ce.nombre,
    'vacuna_id',c.vacuna_id,'vacuna',v.nombre) order by c.nombre,c.id)
    from public.campanas c join public.centros ce on ce.id=c.centro_id
    join public.vacunas v on v.id=c.vacuna_id
    where c.estado='Activa' and v_hoy between c.fecha_inicio and c.fecha_fin
      and operaciones_privadas.autorizado(c.centro_id)), '[]'::jsonb);
end $$;
create function public.sal_piloto_contexto(p_documento text default null,p_centro bigint default null)
returns jsonb language sql security invoker set search_path='' as $$
 select operaciones_privadas.piloto_contexto(p_documento,p_centro)
$$;

create function operaciones_privadas.piloto_borrador(
 p_accion text,p_id uuid default null,p_paciente bigint default null,
 p_campana bigint default null,p_lote bigint default null,p_dosis text default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
 v_actor uuid:=auth.uid();
 v_hoy date:=(now() at time zone 'America/La_Paz')::date;
 v_b operaciones_privadas.borradores_vacunacion;
 v_c public.campanas;
 v_l public.lotes;
 v_r jsonb;
begin
 if not public.es_personal() or v_actor is null then
   raise exception 'No autorizado' using errcode='42501';
 end if;
 -- Serializa preparación, consulta, confirmación y descarte por operador.
 perform pg_advisory_xact_lock(hashtextextended('sal-borrador:'||v_actor::text,0));
 select * into v_b from operaciones_privadas.borradores_vacunacion
  where actor_id=v_actor and estado in ('pendiente','confirmado') for update;
 if found and (not operaciones_privadas.autorizado(v_b.centro_id)
    or not operaciones_privadas.paciente_autorizado(v_b.paciente_id,v_b.centro_id)) then
   raise exception 'Sede no autorizada' using errcode='42501';
 end if;
 if p_accion='preparar' then
   if v_b.id is not null then
     if v_b.id is distinct from p_id or v_b.paciente_id is distinct from p_paciente
        or v_b.campana_id is distinct from p_campana or v_b.lote_id is distinct from p_lote
        or v_b.dosis is distinct from p_dosis then
       raise exception 'Existe una operación pendiente de revisión';
     end if;
   else
     if p_id is null or p_paciente is null or p_campana is null or p_lote is null
        or p_dosis is null or p_dosis not in ('Dosis 1','Dosis 2','Dosis de refuerzo') then
       raise exception 'Datos incompletos';
     end if;
     select * into v_c from public.campanas where id=p_campana;
     if not found or not operaciones_privadas.autorizado(v_c.centro_id)
        or v_c.estado<>'Activa' or v_hoy not between v_c.fecha_inicio and v_c.fecha_fin then
       raise exception 'Campaña no autorizada o no activa';
     end if;
     if not operaciones_privadas.paciente_autorizado(p_paciente,v_c.centro_id) then
       raise exception 'Paciente no autorizado en esta sede' using errcode='42501';
     end if;
     select * into v_l from public.lotes where id=p_lote;
     if not found or v_l.centro_id<>v_c.centro_id or v_l.vacuna_id<>v_c.vacuna_id
        or v_l.cantidad<1 or v_l.vence<v_hoy or v_l.estado_operativo<>'Habilitado'
        or not operaciones_privadas.producto_aprobado(v_l.producto_id) then
       raise exception 'Lote no disponible';
     end if;
     insert into operaciones_privadas.borradores_vacunacion(id,actor_id,centro_id,paciente_id,campana_id,lote_id,dosis,fecha)
       values(p_id,v_actor,v_c.centro_id,p_paciente,p_campana,p_lote,p_dosis,v_hoy) returning * into v_b;
   end if;
 elsif p_accion='consultar' then
   if v_b.id is null then return null; end if;
 elsif p_accion in ('confirmar','descartar','reconocer') then
   if v_b.id is null or v_b.id is distinct from p_id then raise exception 'Operación no encontrada'; end if;
   if p_accion='confirmar' and v_b.estado='pendiente' then
     perform operaciones_privadas.abrir_atencion(v_b.id,v_b.paciente_id,v_b.centro_id);
     v_r:=operaciones_privadas.registrar(v_b.id,v_b.id,v_b.campana_id,v_b.lote_id,v_b.dosis,v_b.fecha,null,'');
     update operaciones_privadas.borradores_vacunacion set estado='confirmado',respuesta=v_r
       where id=v_b.id returning * into v_b;
   elsif p_accion='descartar' then
     if v_b.estado<>'pendiente' then raise exception 'La operación ya fue confirmada'; end if;
     update operaciones_privadas.borradores_vacunacion set estado='descartado' where id=v_b.id;
     return null;
   elsif p_accion='reconocer' then
     if v_b.estado<>'confirmado' then raise exception 'No existe confirmación'; end if;
     update operaciones_privadas.borradores_vacunacion set estado='reconocido' where id=v_b.id;
     return null;
   end if;
 else raise exception 'Acción inválida';
 end if;
 return (select jsonb_build_object('id',v_b.id,'estado',v_b.estado,'fecha',v_b.fecha,
   'paciente',p.nombres||' '||p.apellidos,'campana',c.nombre,'lote',l.codigo,
   'dosis',v_b.dosis,'respuesta',v_b.respuesta,
   'producto',pr.nombre_comercial,'presentacion',pr.presentacion)
   from public.pacientes p,public.campanas c,public.lotes l,operaciones_privadas.productos pr
   where p.id=v_b.paciente_id and c.id=v_b.campana_id and l.id=v_b.lote_id and pr.id=l.producto_id);
end $$;
create function public.sal_piloto_borrador(
 p_accion text,p_id uuid default null,p_paciente bigint default null,
 p_campana bigint default null,p_lote bigint default null,p_dosis text default null
) returns jsonb language sql security invoker set search_path='' as $$
 select operaciones_privadas.piloto_borrador(p_accion,p_id,p_paciente,p_campana,p_lote,p_dosis)
$$;
revoke all on function operaciones_privadas.piloto_contexto(text,bigint),
 public.sal_piloto_contexto(text,bigint),
 operaciones_privadas.piloto_borrador(text,uuid,bigint,bigint,bigint,text),
 public.sal_piloto_borrador(text,uuid,bigint,bigint,bigint,text) from public,anon,authenticated;
grant execute on function operaciones_privadas.piloto_contexto(text,bigint),
 public.sal_piloto_contexto(text,bigint),
 operaciones_privadas.piloto_borrador(text,uuid,bigint,bigint,bigint,text),
 public.sal_piloto_borrador(text,uuid,bigint,bigint,bigint,text) to authenticated;
commit;
