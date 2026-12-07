# Avance de integración — SAL-01/02/03/04

Estado: candidato implementado en rama; NO APROBADO para integración ni operación real.

## Cambios

- SQL candidato en sql/operacion_vacunacion_candidata.sql: atención presencial por ID, autorización por asignación de sede, operación transaccional, clave idempotente por actor, movimiento estructurado y auditoría, FEFO por vacuna y sede.
- Adaptador app/lib/core/healthcare_operations_repository.dart: RPC tipadas, solicitud estable para reintentos y validación de respuesta.
- SupabaseAppStore: bloquea el guardado ficticio de vacunación mientras no exista un recorrido conectado con IDs y atención confirmada. Demo local sin cambios. Este bloqueo es deliberado y no equivale a integración funcional.
- Pruebas SQL secuenciales, script de concurrencia con dos conexiones PostgreSQL y cuatro casos Flutter del adaptador.

## Reproducción en equipo local

No ejecutar en una base remota. Supabase CLI, Docker, psql, Python 3 y Flutter son requisitos.
1. Revisar el código y acordar el contrato con coordinación. Iniciar una instancia LOCAL desechable desde el esquema inicial (consultar supabase --help y supabase start --help).
2. Desde la raíz, con DB local de prueba iniciada:
   `psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -v ON_ERROR_STOP=1 -f docs/healthcare-operations/sql/operacion_vacunacion_candidata.sql`
3. Ejecutar las pruebas secuenciales:
   `psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -v ON_ERROR_STOP=1 -f docs/healthcare-operations/sql/pruebas_operacion.sql`
4. Ejecutar `python3 docs/healthcare-operations/sql/pruebas_concurrencia.py` (deja fixtures sintéticos en la base local desechable).
5. En app/: `flutter pub get`, `flutter analyze`, `flutter test test/healthcare_operations_repository_test.dart`, `flutter test` y `flutter build web`.
6. Validar también API real/PostgREST, permisos y advisors. No usar service_role en cliente.
7. Tras pruebas y revisión, generar migración con Supabase CLI; no copiar este candidato a migraciones activas sin coordinación. No usar db push a producción.

## Estado de verificación

- Inspección de código y commits: realizada.
- Flutter y SQL: NO EJECUTADOS. El entorno no cuenta con Flutter, Dart, psql, Docker ni Supabase CLI; la instancia remota VacunaPlus figura INACTIVE. No se ha alterado.
- CP-S01/02/04/05/06/09: casos SQL escritos, sin ejecución; CP-S03: script de concurrencia escrito, sin ejecución.
- CP-S14: cuatro pruebas del contrato Flutter escritas, sin ejecución. La persistencia segura de la clave al cerrar app y la reconciliación completa de la pantalla quedan pendientes.
- CP-S07/08/10–13/15–18: pendientes, salvo controles preliminares; no hay cifras de rendimiento verificadas.

## Decisiones provisionales y bloqueos

- IDs bigint para entidades existentes, UUID para atención y operación. Atención propia del actor y pertenencia explícita a sede (incluido administrador); alta de asignaciones queda a cargo de coordinación. La fecha del piloto es la jornada actual de La Paz, no captura histórica.
- Lotes existentes empiezan Pendiente; no asumir habilitación clínica. El sistema no certifica aptitud física. Falta flujo autorizado de habilitación y modelo de producto/presentación; FEFO no cubre esa granularidad.
- Se revocan mutaciones directas de lotes/vacunaciones/movimientos y RPC antiguas en el candidato; por eso recepción y reposición segura son condición previa al despliegue. Revisión de grants, pacientes por sede, campañas (incluido contador aplicado) y acceso cruzado sigue pendiente. La política actual de pacientes permite lectura global al personal.
- La idempotencia evita repetir una operación y la atención cerrada evita repetir ese evento; no constituye unicidad clínica entre atenciones diferentes. Requiere esquema clínico aprobado y reglas de deduplicación.
- Atención presencial independiente, aún no integrada con citas. No descontar inventario por reservar. No se han acordado cupos, compromisos ni proyección pública final.
- Las operaciones actuales de otros módulos conectados todavía pueden usar datos locales; esta etapa solo bloquea la vacunación ficticia. No migrar ni activar con pacientes reales.
- integration/testing no existe según inspección anterior. Mantener feature/healthcare-operations, sin merge a main ni PR hacia una base no acordada.

Referencias: [Supabase funciones](https://supabase.com/docs/guides/database/functions), [RLS](https://supabase.com/docs/guides/database/postgres/row-level-security), [entrega mínima del área](https://docs.google.com/document/d/1GpqypEU9cBgLqRp5e866zApsu9zPUdv8w1kYOZn3g58/edit).
