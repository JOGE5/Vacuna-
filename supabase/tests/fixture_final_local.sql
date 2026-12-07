-- Solo una instancia desechable. Puente sintético para pruebas HTTP.
insert into public.pacientes(nombres,apellidos,documento,fecha_nacimiento,sexo)
values('Paciente','Prueba Final','TEST 9436621','1990-01-01','Otro');
insert into operaciones_privadas.paciente_sede(paciente_id,centro_id)
select p.id,c.id from public.pacientes p cross join public.centros c
where p.documento='TEST 9436621' and c.nombre='Centro Norte';

-- Una agenda sintética exclusiva del recorrido HTTP, sin inventar disponibilidad operativa.
-- Si la ejecución sucede cerca del cambio de día, reservar igualmente y mover
-- las verificaciones de llegada a una futura ejecución explícita.
insert into ciudadania.franjas(centro_id,inicio,fin,capacidad)
select id,now()+interval '2 minutes',now()+interval '10 minutes',5
from public.centros where nombre='Centro Norte';
