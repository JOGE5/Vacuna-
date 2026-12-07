-- Explicit delegation: never grants coordination or administrator privileges.
begin;
create function public.regional_asignar_rol(p_id uuid,p_rol text) returns void
language plpgsql security definer set search_path='' as $$
declare target public.perfiles;
begin
 if public.regional_rol() is distinct from 'Administrador' or not public.regional_aal2() or p_id=auth.uid() or p_rol is null or p_rol not in ('Personal de salud','Responsable de sede') then raise exception 'Acceso denegado' using errcode='42501';end if;
 select * into target from public.perfiles where id=p_id for update;
 if not found or not target.activo or target.rol not in ('Personal de salud','Responsable de sede') or not exists(select 1 from operaciones_privadas.personal_sede where perfil_id=p_id and activo) or exists(select 1 from operaciones_privadas.personal_sede where perfil_id=p_id and activo and not public.regional_sede(centro_id)) then raise exception 'Fuera del alcance' using errcode='42501';end if;
 if target.rol=p_rol then return;end if;
 update public.perfiles set rol=p_rol where id=p_id;
 insert into public.regional_auditoria(actor,accion,entidad,resultado,motivo) values(auth.uid(),'asignar_rol',p_id::text,'ok',p_rol);
end;$$;
-- Deterministic operational alerts from recorded facts, not clinical advice.
alter table public.regional_alertas add column origen text;
create unique index regional_alerta_origen on public.regional_alertas(centro_id,origen) where origen is not null;
create function public.regional_generar_alertas() returns void
language plpgsql security definer set search_path='' as $$
begin
 if public.regional_rol() is distinct from 'Coordinador' or not public.regional_aal2() then raise exception 'Acceso denegado' using errcode='42501';end if;
 insert into public.regional_alertas(centro_id,tipo,origen)
 select l.centro_id,'Lote vencido con saldo','lote-vencido:'||l.id::text from public.lotes l where l.cantidad>0 and l.vence<current_date and public.regional_sede(l.centro_id)
 on conflict(centro_id,origen) where origen is not null do nothing;
 insert into public.regional_alertas(centro_id,tipo,origen)
 select q.centro_id,'Solicitud pendiente de reposición','solicitud:'||q.id::text from operaciones_privadas.solicitudes_reposicion q where q.estado='Solicitada' and public.regional_sede(q.centro_id)
 on conflict(centro_id,origen) where origen is not null do nothing;
 insert into public.regional_auditoria(actor,accion,entidad,resultado) values(auth.uid(),'generar_alertas','regional','ok');
end;$$;
revoke execute on function public.regional_asignar_rol(uuid,text),public.regional_generar_alertas() from public,anon;
grant execute on function public.regional_asignar_rol(uuid,text),public.regional_generar_alertas() to authenticated;
commit;
