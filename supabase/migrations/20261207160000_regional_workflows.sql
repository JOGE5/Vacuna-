-- Local/staging only. Requires reviewed regional_management migration.
begin;
-- Direct profile writes were revoked in the previous migration; explicit
-- SECURITY DEFINER functions now authorize each mutation, including activation.
drop trigger antes_de_actualizar_perfil on public.perfiles;
-- Invite reservations protect against concurrent duplicate calls and leave a
-- durable reconciliation record if Auth and SQL cannot both complete.
create table public.regional_invitaciones (
 id uuid primary key default gen_random_uuid(), correo text not null unique,
 nombre text not null, centro_id bigint not null references public.centros(id),
 actor uuid not null, usuario_id uuid unique references auth.users(id),
 estado text not null default 'Reservada' check(estado in ('Reservada','Pendiente','Activa','Revision')),
 creado_en timestamptz not null default now()
);
alter table public.regional_invitaciones enable row level security;
grant select,update on public.regional_invitaciones to service_role;
revoke all on public.regional_invitaciones from public,anon,authenticated;
create function public.regional_reservar_invitacion(p_email text,p_nombre text,p_centro bigint) returns uuid
language plpgsql security definer set search_path='' as $$
declare v_id uuid;
begin
 if public.regional_rol() is distinct from 'Administrador' or not public.regional_aal2() or not public.regional_sede(p_centro) then raise exception 'Acceso denegado' using errcode='42501';end if;
 if p_email is null or length(p_email)>254 or p_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' or p_nombre is null or length(btrim(p_nombre)) not between 2 and 120 then raise exception 'Datos invalidos';end if;
 if not exists(select 1 from public.centros where id=p_centro and abierto and verificado) then raise exception 'Sede no disponible';end if;
 insert into public.regional_invitaciones(correo,nombre,centro_id,actor) values(lower(btrim(p_email)),btrim(p_nombre),p_centro,auth.uid()) returning id into v_id;
 insert into public.regional_auditoria(actor,accion,entidad,centro_id,resultado) values(auth.uid(),'reservar_invitacion',v_id::text,p_centro,'ok');
 return v_id;
end;$$;
-- Only the server can associate the verified Auth user created by invitation.
create function public.regional_finalizar_invitacion(p_id uuid,p_usuario uuid) returns void
language plpgsql security definer set search_path='' as $$
declare i public.regional_invitaciones;
begin
 select * into i from public.regional_invitaciones where id=p_id for update;
 if not found or i.estado<>'Reservada' then raise exception 'Reserva inválida';end if;
 if not exists(select 1 from auth.users where id=p_usuario and lower(email)=i.correo and invited_at is not null) then raise exception 'Identidad no coincide';end if;
 if not exists(select 1 from public.perfiles p join public.regional_membresias m on m.perfil_id=p.id where p.id=i.actor and p.activo and p.rol='Administrador' and m.centro_id=i.centro_id and m.activo) then raise exception 'Actor ya no autorizado';end if;
 update public.perfiles set nombre=i.nombre,rol='Personal de salud',activo=false where id=p_usuario and rol='Ciudadano';
 if not found then raise exception 'Perfil incompatible';end if;
 insert into public.regional_membresias(perfil_id,centro_id,activo) values(p_usuario,i.centro_id,false);
 update public.regional_invitaciones set usuario_id=p_usuario,estado='Pendiente' where id=p_id;
 insert into public.regional_auditoria(actor,accion,entidad,centro_id,resultado) values(i.actor,'invitar_personal',p_usuario::text,i.centro_id,'pendiente');
end;$$;
-- Holder must authenticate with confirmed email, set a password through Auth,
-- then explicitly activate. SQL verifies a password hash exists, never reads it out.
create function public.regional_activar_invitacion() returns boolean
language plpgsql security definer set search_path='' as $$
declare i public.regional_invitaciones;
begin
 select * into i from public.regional_invitaciones where usuario_id=auth.uid() and estado='Pendiente' for update;
 if not found then return false;end if;
 if not exists(select 1 from auth.users where id=auth.uid() and email_confirmed_at is not null and coalesce(encrypted_password,'')<>'') then raise exception 'Complete su credencial';end if;
 if not exists(select 1 from public.perfiles p join public.regional_membresias m on m.perfil_id=p.id where p.id=i.actor and p.activo and p.rol='Administrador' and m.centro_id=i.centro_id and m.activo) or not exists(select 1 from public.centros where id=i.centro_id and abierto and verificado) then raise exception 'Asignación no vigente';end if;
 update public.perfiles set activo=true where id=auth.uid() and rol='Personal de salud' and not activo;
 if not found then raise exception 'Perfil incompatible';end if;
 update public.regional_membresias set activo=true where perfil_id=auth.uid() and centro_id=i.centro_id;
 update public.regional_invitaciones set estado='Activa' where id=i.id;
 insert into public.regional_auditoria(actor,accion,entidad,centro_id,resultado) values(auth.uid(),'activar_invitacion',i.id::text,i.centro_id,'ok');return true;
end;$$;
create function public.regional_invitacion_pendiente() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.regional_invitaciones where usuario_id=auth.uid() and estado='Pendiente');$$;
-- Preserve inventory until the physical receiving area posts a receipt.
create function public.regional_despachar(p_id bigint) returns void language plpgsql security definer set search_path='' as $$
declare q public.regional_solicitudes;
begin
 if public.regional_rol() is distinct from 'Coordinador' or not public.regional_aal2() then raise exception 'Acceso denegado' using errcode='42501';end if;
 select * into q from public.regional_solicitudes where id=p_id for update;
 if not found or not public.regional_sede(q.centro_id) then raise exception 'Acceso denegado' using errcode='42501';end if;
 if q.estado='Despachada' then return;end if;
 if q.estado<>'Aprobada' then raise exception 'Estado incompatible';end if;
 update public.regional_solicitudes set estado='Despachada' where id=p_id;
 insert into public.regional_auditoria(actor,accion,entidad,centro_id,resultado) values(auth.uid(),'despachar',p_id::text,q.centro_id,'ok');
end;$$;
create function public.regional_editar_centro(p_id bigint,p_horario text,p_codigo text,p_municipio text) returns void language plpgsql security definer set search_path='' as $$
begin
 if public.regional_rol() is distinct from 'Coordinador' or not public.regional_aal2() or not public.regional_sede(p_id) then raise exception 'Acceso denegado' using errcode='42501';end if;
 if p_municipio is null or p_municipio not in ('La Paz','El Alto') or p_horario is null or length(btrim(p_horario)) not between 3 and 200 or p_codigo is null or length(btrim(p_codigo)) not between 1 and 50 then raise exception 'Datos invalidos';end if;
 update public.centros set horario=btrim(p_horario),codigo_oficial=btrim(p_codigo),municipio=p_municipio,verificado=true where id=p_id;
 insert into public.regional_auditoria(actor,accion,entidad,centro_id,resultado) values(auth.uid(),'editar_centro',p_id::text,p_id,'ok');
end;$$;
-- Existing users cannot execute the service-only step directly.
revoke execute on function public.regional_finalizar_invitacion(uuid,uuid) from public,anon,authenticated;
grant execute on function public.regional_finalizar_invitacion(uuid,uuid) to service_role;
revoke execute on function public.regional_reservar_invitacion(text,text,bigint),public.regional_activar_invitacion(),public.regional_invitacion_pendiente(),public.regional_despachar(bigint),public.regional_editar_centro(bigint,text,text,text) from public,anon;
grant execute on function public.regional_reservar_invitacion(text,text,bigint),public.regional_activar_invitacion(),public.regional_invitacion_pendiente(),public.regional_despachar(bigint),public.regional_editar_centro(bigint,text,text,text) to authenticated;
commit;
