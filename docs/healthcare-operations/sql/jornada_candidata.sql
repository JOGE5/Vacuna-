-- SAL-12 y SAL-13: candidatos de no vacunación y conciliación al corte.
-- Solo entorno local desechable; los motivos clínicos requieren aprobación.
begin;
create table operaciones_privadas.motivos_no_vacunacion (
 id bigint generated always as identity primary key,
 codigo text not null, version text not null, descripcion text not null,
 fuente text not null, estado text not null default 'Borrador'
 check(estado in ('Borrador','Aprobado','Retirado')),
 revisor_id uuid references public.perfiles(id), revisado_en timestamptz,
 unique(codigo,version),
 check(btrim(codigo)<>'' and btrim(version)<>'' and btrim(descripcion)<>'' and btrim(fuente)<>''),
 check(estado<>'Aprobado' or (revisor_id is not null and revisado_en is not null))
);
create table operaciones_privadas.no_vacunaciones (
 atencion_id uuid primary key references operaciones_privadas.atenciones(id),
 motivo_id bigint not null references operaciones_privadas.motivos_no_vacunacion(id),
 actor_id uuid not null references public.perfiles(id),
 creado_en timestamptz not null default now()
);
alter table operaciones_privadas.motivos_no_vacunacion enable row level security;
alter table operaciones_privadas.no_vacunaciones enable row level security;
revoke all on operaciones_privadas.motivos_no_vacunacion,operaciones_privadas.no_vacunaciones
 from public,anon,authenticated;
create function operaciones_privadas.no_vacunar(p_id uuid,p_paciente bigint,p_centro bigint,p_motivo bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a operaciones_privadas.atenciones; n operaciones_privadas.no_vacunaciones;
begin
 if p_id is null or p_motivo is null or not operaciones_privadas.paciente_autorizado(p_paciente,p_centro)
   or not operaciones_privadas.autorizado(p_centro) then
   raise exception 'Atención no autorizada o incompleta' using errcode='42501';
 end if;
 perform operaciones_privadas.abrir_atencion(p_id,p_paciente,p_centro);
 select * into a from operaciones_privadas.atenciones where id=p_id for update;
 select * into n from operaciones_privadas.no_vacunaciones where atencion_id=p_id;
 if found then
   if n.motivo_id<>p_motivo or n.actor_id<>auth.uid() then
     raise exception 'Motivo incompatible con el registro existente' using errcode='23505';
   end if;
 elsif a.estado<>'En atención' then raise exception 'Atención ya cerrada';
 else
   if not exists(select 1 from operaciones_privadas.motivos_no_vacunacion
       where id=p_motivo and estado='Aprobado') then raise exception 'Motivo no aprobado'; end if;
   insert into operaciones_privadas.no_vacunaciones(atencion_id,motivo_id,actor_id)
     values(p_id,p_motivo,auth.uid());
   update operaciones_privadas.atenciones set estado='No vacunada',cerrado_en=now() where id=p_id;
 end if;
 return jsonb_build_object('id',p_id,'estado','No vacunada','motivo_id',p_motivo);
end $$;
create function public.sal_no_vacunacion(p_id uuid,p_paciente bigint,p_centro bigint,p_motivo bigint)
returns jsonb language sql security invoker set search_path='' as $$
 select operaciones_privadas.no_vacunar(p_id,p_paciente,p_centro,p_motivo)
$$;
create function operaciones_privadas.motivos_aprobados(p_centro bigint)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not operaciones_privadas.autorizado(p_centro) then raise exception 'Sede no autorizada' using errcode='42501'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',id,'codigo',codigo,'version',version,
 'descripcion',descripcion,'fuente',fuente) order by codigo,version) from operaciones_privadas.motivos_no_vacunacion
 where estado='Aprobado'),'[]'::jsonb);
end $$;
create function public.sal_motivos_no_vacunacion(p_centro bigint)
returns jsonb language sql stable security invoker set search_path='' as $$
 select operaciones_privadas.motivos_aprobados(p_centro)
$$;

-- Conciliación al corte, no cierre administrativo de toda la sede.
-- El conteo físico es de dosis aceptadas (no retenidas/rechazadas).
-- No realiza ajustes ni bloquea operaciones posteriores; muestra si hubo movimientos después.
create table operaciones_privadas.cortes_inventario (
 lote_id bigint not null references public.lotes(id),
 fecha date not null,
 apertura_actor uuid not null references public.perfiles(id),
 apertura_en timestamptz not null default now(),
 saldo_apertura integer not null check(saldo_apertura>=0),
 movimiento_apertura bigint not null,
 corte_actor uuid references public.perfiles(id),
 corte_en timestamptz,
 movimiento_corte bigint,
 entradas bigint, salidas bigint, saldo_teorico bigint, saldo_sistema integer,
 contadas integer check(contadas>=0), motivo text,
 primary key(lote_id,fecha),
 check((corte_en is null and corte_actor is null and contadas is null) or
  (corte_en is not null and corte_actor is not null and contadas is not null))
);
alter table operaciones_privadas.cortes_inventario enable row level security;
revoke all on operaciones_privadas.cortes_inventario from public,anon,authenticated;
create function operaciones_privadas.corte_inventario(p_accion text,p_lote bigint,p_contadas integer default null,p_motivo text default '')
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 hoy date:=(now() at time zone 'America/La_Paz')::date;
 l public.lotes; c operaciones_privadas.cortes_inventario;
 ultimo bigint; e bigint; s bigint; teorico bigint; motivo_limpio text:=btrim(coalesce(p_motivo,''));
begin
 select * into l from public.lotes where id=p_lote for update;
 if not found or not operaciones_privadas.autorizado(l.centro_id) then
   raise exception 'Lote no autorizado' using errcode='42501'; end if;
 select coalesce(max(id),0) into ultimo from public.movimientos where lote_id=p_lote;
 select * into c from operaciones_privadas.cortes_inventario where lote_id=p_lote and fecha=hoy for update;
 if p_accion='abrir' then
   if c.lote_id is null then
     insert into operaciones_privadas.cortes_inventario(lote_id,fecha,apertura_actor,saldo_apertura,movimiento_apertura)
     values(p_lote,hoy,auth.uid(),l.cantidad,ultimo) returning * into c;
   end if;
 elsif p_accion='consultar' then
   null;
 elsif p_accion='cortar' then
   if c.lote_id is null or p_contadas is null or p_contadas<0 then raise exception 'Falta apertura o conteo válido'; end if;
   if c.corte_en is not null then
     if c.contadas<>p_contadas or c.motivo is distinct from motivo_limpio then
       raise exception 'El corte ya existe con otros datos' using errcode='23505'; end if;
   else
     select coalesce(sum(cantidad) filter(where tipo='Entrada'),0),
            coalesce(sum(cantidad) filter(where tipo='Salida'),0)
       into e,s from public.movimientos where lote_id=p_lote and id>c.movimiento_apertura and id<=ultimo;
     teorico:=c.saldo_apertura::bigint+e-s;
     if (teorico<>l.cantidad or p_contadas<>l.cantidad) and motivo_limpio='' then
       raise exception 'Documenta la diferencia sin modificar inventario'; end if;
     update operaciones_privadas.cortes_inventario
       set corte_actor=auth.uid(),corte_en=now(),movimiento_corte=ultimo,entradas=e,salidas=s,
           saldo_teorico=teorico,saldo_sistema=l.cantidad,contadas=p_contadas,motivo=motivo_limpio
       where lote_id=p_lote and fecha=hoy returning * into c;
   end if;
 else raise exception 'Acción inválida'; end if;
 if c.lote_id is null then return jsonb_build_object('id',p_lote,'estado','Sin apertura','fecha',hoy); end if;
 return jsonb_build_object('id',p_lote,'estado',case when c.corte_en is null then 'Abierto' else 'Corte registrado' end,
 'fecha',hoy,'apertura',c.saldo_apertura,'entradas',c.entradas,'salidas',c.salidas,
 'saldo_teorico',c.saldo_teorico,'saldo_sistema',c.saldo_sistema,'contadas',c.contadas,
 'diferencia_registro',c.saldo_sistema-c.saldo_teorico,'diferencia_fisica',c.contadas-c.saldo_sistema,
 'motivo',c.motivo,'movimientos_posteriores',coalesce(ultimo>c.movimiento_corte,false));
end $$;
create function public.sal_corte_inventario(p_accion text,p_lote bigint,p_contadas integer default null,p_motivo text default '')
returns jsonb language sql security invoker set search_path='' as $$
 select operaciones_privadas.corte_inventario(p_accion,p_lote,p_contadas,p_motivo)
$$;
revoke all on function operaciones_privadas.no_vacunar(uuid,bigint,bigint,bigint),
 public.sal_no_vacunacion(uuid,bigint,bigint,bigint),operaciones_privadas.motivos_aprobados(bigint),
 public.sal_motivos_no_vacunacion(bigint),operaciones_privadas.corte_inventario(text,bigint,integer,text),
 public.sal_corte_inventario(text,bigint,integer,text) from public,anon,authenticated;
grant execute on function operaciones_privadas.no_vacunar(uuid,bigint,bigint,bigint),
 public.sal_no_vacunacion(uuid,bigint,bigint,bigint),operaciones_privadas.motivos_aprobados(bigint),
 public.sal_motivos_no_vacunacion(bigint),operaciones_privadas.corte_inventario(text,bigint,integer,text),
 public.sal_corte_inventario(text,bigint,integer,text) to authenticated;
create function public.sal_no_vacunacion_referencia(p_referencia text,p_paciente bigint,p_centro bigint,p_motivo bigint)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare ref text:=btrim(p_referencia);
begin
 if auth.uid() is null or ref is null or length(ref) not between 4 and 80 then
   raise exception 'Referencia de atención obligatoria'; end if;
 return operaciones_privadas.no_vacunar(md5('sal-no-vacuna:'||auth.uid()::text||':'||ref)::uuid,
  p_paciente,p_centro,p_motivo);
end $$;
revoke all on function public.sal_no_vacunacion_referencia(text,bigint,bigint,bigint) from public,anon,authenticated;
grant execute on function public.sal_no_vacunacion_referencia(text,bigint,bigint,bigint) to authenticated;
commit;
