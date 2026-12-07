> En `integration/review-regional`, Supabase local aplica las migraciones sanitarias en orden al arrancar. La guía histórica de abajo describe `84b22a4`. Sigue el [procedimiento regional](../integration/review-regional/README.md) para reproducir la integración.

# Piloto conectado de vacunación (solo datos sintéticos)

Este recorrido no modifica la base remota. No es una aplicación clínica autorizada. La ruta /vaccination en modo conectado solo habilita el piloto con VACUNAPLUS_OPERATIONS_PILOT=true y URL local; el modo demo mantiene su recorrido anterior.

## Preparación gratuita

En una máquina con Docker, Supabase CLI compatible, psql y Flutter, clonar la rama feature/healthcare-operations. Consultar `supabase start --help` y ejecutar `supabase start` desde la raíz del repo (necesita Auth y API, no solo PostgreSQL).

Desde la raíz y SOLO contra la base desechable:

```bash
DB=postgresql://postgres:postgres@127.0.0.1:54322/postgres
psql "$DB" -v ON_ERROR_STOP=1 -f docs/healthcare-operations/sql/operacion_vacunacion_candidata.sql
psql "$DB" -v ON_ERROR_STOP=1 -f docs/healthcare-operations/sql/piloto_interfaz.sql
psql "$DB" -v ON_ERROR_STOP=1 -f docs/healthcare-operations/sql/logistica_protocolos_candidata.sql
psql "$DB" -v ON_ERROR_STOP=1 -f docs/healthcare-operations/sql/panel_logistico.sql
psql "$DB" -v ON_ERROR_STOP=1 -f docs/healthcare-operations/sql/jornada_candidata.sql
psql "$DB" -v ON_ERROR_STOP=1 -f docs/healthcare-operations/sql/datos_piloto_local.sql
supabase status
```

La fixture requiere la cuenta sintética de seed.sql. Usar la clave PUBLICABLE local que muestre supabase status, nunca service_role. No reutilizar los datos del servidor remoto.

```bash
cd app
flutter pub get
flutter run -d chrome --web-port 41287 \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=TU_CLAVE_PUBLICABLE_LOCAL \
  --dart-define=VACUNAPLUS_OPERATIONS_PILOT=true
```

Iniciar sesión con la cuenta de personal sintética de seed.sql, abrir Registrar vacunación, seleccionar TEST PILOTO - CAMPAÑA, buscar TEST-PILOTO-001, verificar identidad de prueba, escoger producto/presentación, lote y etiqueta sintética, preparar y confirmar. Comprobar el ID del comprobante. Cerrar y reabrir antes de reconocer el comprobante: debe recuperarse desde servidor. No aplicar una vacuna real en esta prueba.

## Evidencia y límites

- La primera ejecución CI (47751870376, commit 5fc1591) pasó SQL, concurrencia, análisis, pruebas Flutter y compilación web.
- Las nuevas pruebas de borradores y pantalla requieren una nueva ejecución CI. Ver resultado del commit más reciente antes de afirmar aprobación.
- El borrador se guarda en servidor, con un registro pendiente o confirmado no reconocido por actor. La confirmación abre atención y registra la dosis atómicamente. No guarda nombres, documentos ni payload clínico en el dispositivo. El servidor restringe las acciones del borrador por actor y sede. La asignación paciente-sede y el catálogo/producto/presentación ya fueron validados con datos sintéticos. Falta aprobar el proceso real de asignación, unicidad clínica entre atenciones y protocolos oficiales. No se ha probado todavía el recorrido completo con PostgREST y navegador.
- No integra citas ciudadanas. No usa recomendaciones clínicas provisionales. Otras pantallas de AppStore conectado aún contienen datos demo; el piloto no cambia esos módulos.
- No subir los candidatos a migraciones automáticas ni desplegar en producción. Revisar roles, contratos y datos aprobados antes de pasar a integration/testing.

## Demostración logística

Abrir Inventario para entrar al panel conectado. Seleccionar TEST PILOTO - SEDE SINTÉTICA y TEST PRODUCTO. Registrar una solicitud con referencia única no personal y cantidad 10. En otra sesión, ingresar como administrador de prueba de seed.sql y aprobar 8, registrar despacho externo 7 con referencia TEST-DESPACHO. Volver como personal de prueba, registrar recepción parcial en TEST-PILOTO-LOTE-01 con referencia TEST-REC-001, aceptadas 2, retenidas 1, rechazadas 1 y motivo TEST diferencia. Una recepción posterior de las 3 restantes usa otra referencia TEST-REC-002. Reutilizar exactamente la misma referencia y datos ante respuesta incierta; no crear otra referencia para el mismo evento. Consultar protocolo: aparece exclusivamente el documento ficticio aprobado. El panel muestra agregados del servidor y hasta 100 solicitudes/lotes, no garantiza cobertura de todo el catálogo.

No hay traslado interno, alta de lotes, gestión de protocolos por UI ni cierre administrativo completo todavía. El corte por lote y la no vacunación son pilotos sintéticos. Las referencias de solicitud son idempotentes por actor y las de recepción por solicitud; no son una identificación clínica. No activar producción sin revisión de seguridad y contratos.

## Jornada

Seleccionar sede en Inventario y Registrar no vacunación; ingresar TEST-PILOTO-001 y una referencia sintética estable, verificar identidad y elegir el motivo TEST. La atención no descuenta stock. Para conciliación, pulsar el icono del lote, abrir y después registrar conteo de dosis aceptadas y motivo si hay diferencias. El corte no ajusta inventario ni impide movimientos posteriores, que se señalan explícitamente. El cálculo del punto de reposición es manual: todos los parámetros se ingresan explícitamente, no usa valores inventados ni crea pedidos. No sustituye una política validada de consumo/compromisos.
