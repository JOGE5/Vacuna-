-- SOLO instancia local desechable, después de los cuatro candidatos.
-- Datos explícitamente sintéticos. Usa la cuenta local de seed.sql.
begin;
do $$
declare actor uuid := '11111111-1111-4111-8111-111111111111';
 v bigint; c bigint; prod bigint; hoy date := (now() at time zone 'America/La_Paz')::date;
begin
 if not exists (select 1 from public.perfiles where id=actor
     and correo='ana.torres@example.com' and rol='Personal de salud' and activo) then
   raise exception 'Primero cargar el seed local de demostración';
 end if;
 insert into public.vacunas(nombre) values('TEST PILOTO - NO CLÍNICO')
 returning id into v;
 insert into public.centros(nombre,direccion,horario,lat,lng,verificado)
 values('TEST PILOTO - SEDE SINTÉTICA','Sin dirección real','Prueba',0,0,true)
 returning id into c;
 insert into operaciones_privadas.personal_sede values(actor,c),('22222222-2222-4222-8222-222222222222',c);
 insert into operaciones_privadas.productos(vacuna_id,nombre_comercial,fabricante,presentacion,fuente,estado,revisor_id,revisado_en)
 values(v,'TEST PRODUCTO','TEST FABRICANTE','TEST PRESENTACIÓN','Fixture no clínica','Aprobado',actor,now()) returning id into prod;
 insert into operaciones_privadas.protocolos(producto_id,version,titulo,fuente,fecha_documento,estado,revisor_id,revisado_en)
 values(prod,'TEST-v1','TEST DOCUMENTO NO CLÍNICO','Fixture local sin instrucciones sanitarias',hoy,'Aprobado',actor,now());
 insert into public.pacientes(nombres,apellidos,documento,fecha_nacimiento,sexo)
 values('Paciente','Sintético Piloto','TEST-PILOTO-001','1990-01-01','Otro');
 insert into operaciones_privadas.paciente_sede
 select id,c from public.pacientes where documento='TEST-PILOTO-001';
 insert into public.campanas(nombre,vacuna_id,poblacion_objetivo,centro_id,estado,fecha_inicio,fecha_fin,meta)
 values('TEST PILOTO - CAMPAÑA',v,'Prueba sintética',c,'Activa',hoy,hoy+7,20);
 insert into public.lotes(codigo,vacuna_id,centro_id,cantidad,vence,estado_operativo,habilitado_por,habilitado_en,producto_id)
 values('TEST-PILOTO-LOTE-01',v,c,10,hoy+10,'Habilitado',actor,now(),prod);
 insert into operaciones_privadas.motivos_no_vacunacion(codigo,version,descripcion,fuente,estado,revisor_id,revisado_en)
 values('TEST','v1','Motivo exclusivamente sintético','Fixture local no clínico','Aprobado',actor,now());
end $$;
commit;
