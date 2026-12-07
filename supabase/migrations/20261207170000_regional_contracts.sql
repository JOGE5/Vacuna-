-- Local/staging. Contracts for the operation and ML areas, not clinical logic.
begin;
create function public.regional_solicitar(p_centro bigint,p_vacuna bigint,p_cantidad integer) returns bigint
language plpgsql security definer set search_path='' as $$
declare v_id bigint;
begin
 if public.regional_rol() is distinct from 'Responsable de sede' or not public.regional_aal2() or not public.regional_sede(p_centro) then raise exception 'Acceso denegado' using errcode='42501';end if;
 if p_cantidad is null or p_cantidad not between 1 and 1000000 or not exists(select 1 from public.centros where id=p_centro and abierto and verificado) then raise exception 'Solicitud inválida';end if;
 insert into public.regional_solicitudes(centro_id,vacuna_id,cantidad,creado_por) values(p_centro,p_vacuna,p_cantidad,auth.uid()) returning id into v_id;
 insert into public.regional_auditoria(actor,accion,entidad,centro_id,resultado) values(auth.uid(),'solicitar_reposicion',v_id::text,p_centro,'ok');return v_id;
end;$$;
-- Physical receipt is only posted by the responsible assigned to that site.
-- It uses an existing lot matching product/site; no unverified lot is created.
create function public.regional_recibir(p_id bigint,p_lote bigint) returns void
language plpgsql security definer set search_path='' as $$
declare q public.regional_solicitudes;
begin
 if public.regional_rol() is distinct from 'Responsable de sede' or not public.regional_aal2() then raise exception 'Acceso denegado' using errcode='42501';end if;
 select * into q from public.regional_solicitudes where id=p_id for update;
 if not found or not public.regional_sede(q.centro_id) then raise exception 'Acceso denegado' using errcode='42501';end if;
 if q.estado='Recibida' then return;end if;
 if q.estado<>'Despachada' then raise exception 'Estado incompatible';end if;
 update public.lotes set cantidad=cantidad+q.cantidad where id=p_lote and centro_id=q.centro_id and vacuna_id=q.vacuna_id and vence>=current_date;
 if not found then raise exception 'Lote no válido para esta recepción';end if;
 insert into public.movimientos(lote_id,tipo,cantidad,detalle) values(p_lote,'Entrada',q.cantidad,'Recepción regional '||p_id::text);
 update public.regional_solicitudes set estado='Recibida' where id=p_id;
 insert into public.regional_auditoria(actor,accion,entidad,centro_id,resultado) values(auth.uid(),'recibir',p_id::text,q.centro_id,'ok');
end;$$;
create function public.regional_lotes_recepcion(p_id bigint) returns table(id bigint,codigo text,vence date)
language sql stable security definer set search_path='' as $$
 select l.id,l.codigo,l.vence from public.lotes l join public.regional_solicitudes q on q.centro_id=l.centro_id and q.vacuna_id=l.vacuna_id where q.id=p_id and q.estado='Despachada' and public.regional_rol()='Responsable de sede' and public.regional_aal2() and public.regional_sede(l.centro_id) and l.vence>=current_date order by l.vence;$$;
create or replace function public.regional_bandeja() returns table(id bigint,centro text,vacuna text,cantidad integer,estado text)
language sql stable security definer set search_path='' as $$
 select q.id,c.nombre,v.nombre,q.cantidad,q.estado from public.regional_solicitudes q join public.centros c on c.id=q.centro_id join public.vacunas v on v.id=q.vacuna_id where public.regional_rol() in ('Coordinador','Responsable de sede') and public.regional_sede(q.centro_id) order by q.creado_en desc limit 100;$$;
create or replace function public.regional_centros() returns table(id bigint,nombre text,municipio text,codigo_oficial text,horario text,verificado boolean,abierto boolean)
language sql stable security definer set search_path='' as $$
 select c.id,c.nombre,c.municipio,c.codigo_oficial,c.horario,c.verificado,c.abierto from public.centros c where public.regional_rol() in ('Coordinador','Administrador','Responsable de sede') and public.regional_sede(c.id) order by c.municipio,c.nombre;$$;
-- Published predictions only; the coordination client cannot publish or train.
create table public.regional_pronosticos (
 id bigint generated always as identity primary key, centro_id bigint not null references public.centros(id),
 indicador text not null, unidad text not null, modelo text not null, version text not null,
 corte timestamptz not null, horizonte_inicio date not null,horizonte_fin date not null,
 valor numeric not null check(valor>=0), limite_inferior numeric, limite_superior numeric,
 publicado boolean not null default false,
 check(horizonte_fin>=horizonte_inicio),check(limite_inferior is null or limite_inferior<=valor),check(limite_superior is null or limite_superior>=valor)
);
alter table public.regional_pronosticos enable row level security;
revoke all on public.regional_pronosticos from public,anon,authenticated;
grant select,insert,update on public.regional_pronosticos to service_role;
create function public.regional_pronosticos_lista() returns table(centro text,municipio text,indicador text,unidad text,modelo text,version text,corte timestamptz,horizonte_inicio date,horizonte_fin date,valor numeric,limite_inferior numeric,limite_superior numeric)
language sql stable security definer set search_path='' as $$
 select c.nombre,c.municipio,p.indicador,p.unidad,p.modelo,p.version,p.corte,p.horizonte_inicio,p.horizonte_fin,p.valor,p.limite_inferior,p.limite_superior from public.regional_pronosticos p join public.centros c on c.id=p.centro_id where public.regional_rol()='Coordinador' and public.regional_sede(c.id) and p.publicado and p.corte<=now() order by p.corte desc limit 100;$$;
revoke execute on function public.regional_solicitar(bigint,bigint,integer),public.regional_recibir(bigint,bigint),public.regional_lotes_recepcion(bigint),public.regional_pronosticos_lista() from public,anon;
grant execute on function public.regional_solicitar(bigint,bigint,integer),public.regional_recibir(bigint,bigint),public.regional_lotes_recepcion(bigint),public.regional_pronosticos_lista() to authenticated;
commit;
