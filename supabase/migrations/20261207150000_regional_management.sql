-- Propuesta de integración: aplicar SOLO en Supabase local/staging con aprobación.
-- Los centros existentes quedan sin municipio verificado hasta su clasificación.
begin;
alter table public.perfiles drop constraint perfiles_rol_check;
alter table public.perfiles add constraint perfiles_rol_check check (rol in ('Administrador','Coordinador','Responsable de sede','Personal de salud','Ciudadano'));
alter table public.centros add column municipio text check (municipio in ('La Paz','El Alto')),
 add column codigo_oficial text unique, add column verificado boolean not null default false;
create table public.regional_auditoria (
 id bigint generated always as identity primary key, actor uuid not null,
 accion text not null, entidad text not null, centro_id bigint references public.centros(id),
 fecha timestamptz not null default now(), resultado text not null,
 motivo text not null default '', correlacion uuid not null default gen_random_uuid()
);
create table public.regional_alertas (
 id bigint generated always as identity primary key, centro_id bigint not null references public.centros(id),
 tipo text not null, estado text not null default 'Abierta' check(estado in ('Abierta','Reconocida','Resuelta')),
 creado_en timestamptz not null default now(), actualizado_en timestamptz, asignado_a uuid references public.perfiles(id)
);
alter table public.regional_auditoria enable row level security;
alter table public.regional_alertas enable row level security;
revoke all on public.regional_auditoria,public.regional_alertas from anon,authenticated;
-- Comprobación de estado vigente, identidad y ámbito. El administrador no hereda acceso clínico.
create function public.regional_rol() returns text language sql stable security definer set search_path='' as $$
 select rol from public.perfiles where id=auth.uid() and activo;
$$;
create function public.regional_sede(p_centro bigint) returns boolean language sql stable security definer set search_path='' as $$
 select operaciones_privadas.sede_asignada(p_centro);
$$;
create function public.regional_aal2() returns boolean language sql stable set search_path='' as $$
 select coalesce(auth.jwt()->>'aal','')='aal2';
$$;
-- Políticas existentes eran globales. Cerrar acceso clínico no delimitable hasta acuerdo.
create or replace function public.es_personal() returns boolean language sql stable security definer set search_path='' as $$
 select coalesce(public.regional_rol() in ('Personal de salud','Responsable de sede'),false);
$$;
create or replace function public.es_admin() returns boolean language sql stable security definer set search_path='' as $$
 select coalesce(public.regional_rol()='Administrador' and public.regional_aal2(),false);
$$;
drop policy "Administrador gestiona" on public.perfiles;
drop policy "Ver perfiles" on public.perfiles;
create policy "Perfil propio activo" on public.perfiles for select to authenticated using(id=auth.uid() and activo);
drop policy "Editar mi perfil" on public.perfiles;
-- No modificación directa de identidad; futuras operaciones pasan por RPC explícita.
revoke insert,update,delete on public.perfiles from authenticated,anon;
drop policy "Personal gestiona" on public.centros;
drop policy "Personal gestiona" on public.vacunas;
-- RPC heredadas omiten alcance; se cierran hasta validar contrato clínico y paciente/sede.
revoke execute on function public.registrar_vacunacion(bigint,bigint,bigint,text,date,date,text),public.registrar_entrada(bigint,integer) from public,anon,authenticated;
-- La información ciudadana de campañas debe acordarse: no exponer tabla operativa completa.
drop policy "Lectura pública" on public.campanas;
create policy "Campanas de sede" on public.campanas for select to authenticated using(public.es_personal() and public.regional_sede(centro_id));
create index regional_vacunaciones_centro_fecha on public.vacunaciones(centro_id,fecha);
create index regional_solicitudes_centro_estado on operaciones_privadas.solicitudes_reposicion(centro_id,estado);
-- Directorio scoped para coordinación/identidades; no datos clínicos de pacientes.
create function public.regional_centros() returns table(id bigint,nombre text,municipio text,codigo_oficial text,horario text,verificado boolean,abierto boolean)
language sql stable security definer set search_path='' as $$
 select c.id,c.nombre,c.municipio,c.codigo_oficial,c.horario,c.verificado,c.abierto from public.centros c
 where public.regional_rol() in ('Coordinador','Administrador') and public.regional_sede(c.id) order by c.municipio,c.nombre;
$$;
create function public.regional_dashboard(p_municipio text default null,p_centro bigint default null,p_desde date default current_date-30,p_hasta date default current_date)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare r jsonb;
begin
 if public.regional_rol() is distinct from 'Coordinador' then raise exception 'Acceso denegado' using errcode='42501'; end if;
 if p_municipio is not null and p_municipio not in ('La Paz','El Alto') then raise exception 'Municipio inválido'; end if;
 if p_desde is null or p_hasta is null or p_desde>p_hasta or p_hasta>current_date or p_hasta-p_desde>366 then raise exception 'Periodo inválido'; end if;
 if p_centro is not null and not public.regional_sede(p_centro) then raise exception 'Acceso denegado' using errcode='42501'; end if;
 with sedes as (select c.id,c.nombre,c.municipio from public.centros c where c.verificado and public.regional_sede(c.id) and (p_municipio is null or c.municipio=p_municipio) and (p_centro is null or c.id=p_centro)),
 datos as (select s.id,s.nombre,s.municipio,
 (select count(*) from operaciones_privadas.operaciones_vacunacion o join public.vacunaciones v on v.id=o.vacunacion_id where v.centro_id=s.id and v.fecha between p_desde and p_hasta) dosis_registradas,
 (select coalesce(sum(l.cantidad),0) from public.lotes l where l.centro_id=s.id and l.vence>=current_date) stock_no_vencido,
 (select count(*) from operaciones_privadas.solicitudes_reposicion q where q.centro_id=s.id and q.estado='Solicitada') solicitudes_pendientes,
 (select count(*) from ciudadania.citas ct join ciudadania.franjas f on f.id=ct.franja_id
  where ct.centro_id=s.id and ct.estado<>'cancelada'
    and (f.inicio at time zone 'America/La_Paz')::date between p_desde and p_hasta) citas,
 (select count(*) from ciudadania.citas ct join ciudadania.franjas f on f.id=ct.franja_id
  where ct.centro_id=s.id and (f.inicio at time zone 'America/La_Paz')::date between p_desde and p_hasta
    and exists(select 1 from ciudadania.citas_historial h where h.cita_id=ct.id
               and h.estado_nuevo='llegada')) llegadas,
 (select count(*) from operaciones_privadas.no_vacunaciones nv
  join operaciones_privadas.atenciones a on a.id=nv.atencion_id
  where a.centro_id=s.id and (nv.creado_en at time zone 'America/La_Paz')::date between p_desde and p_hasta) no_vacunados
 from sedes s)
 select jsonb_build_object('corte',now(),'desde',p_desde,'hasta',p_hasta,'sedes',coalesce(jsonb_agg(to_jsonb(datos) order by nombre),'[]'::jsonb),'fuente','confirmaciones sanitarias, lotes, reposiciones y citas','citas',coalesce(sum(citas),0),'llegadas',coalesce(sum(llegadas),0),'no_vacunados',coalesce(sum(no_vacunados),0),'stock_utilizable',null) into r from datos;
 return r;
end; $$;
create function public.regional_cuentas() returns table(id uuid,nombre text,rol text,activo boolean,centro_id bigint,centro text)
language sql stable security definer set search_path='' as $$
 select p.id,p.nombre,p.rol,p.activo,c.id,c.nombre from public.perfiles p join operaciones_privadas.personal_sede m on m.perfil_id=p.id join public.centros c on c.id=m.centro_id
 where public.regional_rol()='Administrador' and public.regional_aal2() and public.regional_sede(c.id) and p.rol in ('Personal de salud','Responsable de sede') order by p.nombre;
$$;
create function public.regional_desactivar(p_id uuid,p_motivo text) returns void language plpgsql security definer set search_path='' as $$
declare objetivo public.perfiles;
begin
 if public.regional_rol() is distinct from 'Administrador' or not public.regional_aal2() or p_id=auth.uid() or p_motivo is null or length(btrim(p_motivo)) not between 3 and 250 then raise exception 'Acceso denegado o motivo inválido' using errcode='42501'; end if;
 select * into objetivo from public.perfiles where id=p_id for update;
 if not found or objetivo.rol not in ('Personal de salud','Responsable de sede') or not exists(select 1 from operaciones_privadas.personal_sede where perfil_id=p_id and activo) or exists(select 1 from operaciones_privadas.personal_sede where perfil_id=p_id and activo and not public.regional_sede(centro_id)) then raise exception 'Cuenta fuera del alcance' using errcode='42501'; end if;
 if not objetivo.activo then return; end if;
 update public.perfiles set activo=false where id=p_id;
 update operaciones_privadas.personal_sede set activo=false where perfil_id=p_id;
 insert into public.regional_auditoria(actor,accion,entidad,resultado,motivo) values(auth.uid(),'desactivar',p_id::text,'ok','Desactivación administrativa');
end; $$;
create function public.regional_alertas_lista() returns table(id bigint,centro text,tipo text,estado text)
language sql stable security definer set search_path='' as $$
 select a.id,c.nombre,a.tipo,a.estado from public.regional_alertas a join public.centros c on c.id=a.centro_id where public.regional_rol()='Coordinador' and public.regional_sede(a.centro_id) order by a.creado_en desc limit 100;
$$;
create function public.regional_alerta_estado(p_id bigint,p_estado text) returns void language plpgsql security definer set search_path='' as $$
declare a public.regional_alertas;
begin
 if public.regional_rol() is distinct from 'Coordinador' or not public.regional_aal2() then raise exception 'Acceso denegado' using errcode='42501'; end if;
 select * into a from public.regional_alertas where id=p_id for update;
 if not found or not public.regional_sede(a.centro_id) then raise exception 'Acceso denegado' using errcode='42501'; end if;
 if not coalesce((a.estado='Abierta' and p_estado='Reconocida') or (a.estado='Reconocida' and p_estado='Resuelta'),false) then raise exception 'Estado incompatible'; end if;
 update public.regional_alertas set estado=p_estado,asignado_a=auth.uid(),actualizado_en=now() where id=p_id;
 insert into public.regional_auditoria(actor,accion,entidad,centro_id,resultado,motivo) values(auth.uid(),'alerta_estado',p_id::text,a.centro_id,'ok',p_estado);
end; $$;
create function public.regional_auditoria_lista() returns table(fecha timestamptz,accion text,entidad text,resultado text,correlacion uuid)
language sql stable security definer set search_path='' as $$
 select a.fecha,a.accion,a.entidad,a.resultado,a.correlacion from public.regional_auditoria a where public.regional_aal2() and ((public.regional_rol()='Coordinador' and public.regional_sede(a.centro_id)) or (public.regional_rol()='Administrador' and a.actor=auth.uid())) order by a.fecha desc limit 100;
$$;
-- Cada función nueva tiene grants explícitos; no acceso anónimo.
revoke execute on function public.regional_rol(),public.regional_sede(bigint),public.regional_aal2(),public.regional_centros(),public.regional_dashboard(text,bigint,date,date),public.regional_cuentas(),public.regional_desactivar(uuid,text),public.regional_alertas_lista(),public.regional_alerta_estado(bigint,text),public.regional_auditoria_lista() from public,anon;
grant execute on function public.regional_rol(),public.regional_sede(bigint),public.regional_aal2(),public.regional_centros(),public.regional_dashboard(text,bigint,date,date),public.regional_cuentas(),public.regional_desactivar(uuid,text),public.regional_alertas_lista(),public.regional_alerta_estado(bigint,text),public.regional_auditoria_lista() to authenticated;
commit;
