> Este informe corresponde a `e5de140`. Para el esquema unificado y sus pruebas consulta la [revisión regional](../review-regional/README.md).

# VacunaPlus en integration/testing

Rama de revisión técnica con datos sanitarios sintéticos. El worktree se creó desde `origin/main` en `d1d549e`. Se fusionó primero Operación Sanitaria (`84b22a4`, merge `5eabccd`) y después Motor Predictivo (`2224cf5`, merge `f7bc069`). Git integró ambos sin conflictos de texto. La revisión de `app.dart`, `AppStore` y `PageShell` conservó las rutas operativas, el acceso predictivo por rol y el límite de ancho configurable. El alcance de la publicación es GitHub. Los candidatos permanecen fuera de `supabase/migrations` y las pruebas de SQL se ejecutaron en instancias locales desechables.

## Funcionalidades y regresión

| Área | Integración verificada | Riesgo o dependencia pendiente |
| --- | --- | --- |
| Vacunación | Borrador persistente, comprobante, confirmación y descuento atómicos, FEFO y reintento idempotente. Dos conexiones concurrentes compitieron por la última dosis y solo una confirmó. | Asignaciones, catálogo y protocolos autorizados, deduplicación clínica entre atenciones, vinculación con citas y circuito de correcciones. |
| Inventario y jornada | Consulta de lotes y protocolos, solicitud con aprobación y despacho, recepciones parciales, no vacunación y corte por lote. | Alta y ajuste de lotes, traslados, liberación de retenidos y cierre de jornada completo. El cálculo manual de reposición exige parámetros explícitos. |
| Pantallas compartidas | Flutter conserva la navegación del demo y un piloto operativo limitado al host local, con bandera y sesión activa de rol autorizado. El piloto predictivo demo identifica su serie como sintética. En modo conectado aparece indisponibilidad de pronósticos. | El `SupabaseAppStore` heredado autentica al usuario, pero otras pantallas como campañas, pacientes, reportes y citas siguen usando estado de demostración. El inicio de sesión por sí solo no convierte esas pantallas en módulos operativos. Falta la prueba continua desde una sesión real del navegador hasta ambos pilotos, además de revisión móvil y de accesibilidad. |
| Análisis y planificación | Se preservaron la política congelada de selección, el registro SQLite de versiones y aprobaciones y los escenarios logísticos reproducibles. Python y Flutter comparten la fixture del pronóstico v1. | Transporte autenticado entre web y motor, mapeo de permisos por sede, autoridad de aprobación, datos locales reales, inventario, capacidad, llegadas y costos verificados. No se evaluaron modelos nuevos durante esta integración. |

Conflicto de comportamiento identificado en la revisión SQL. La instalación del candidato revoca mutaciones directas de campañas, pacientes, lotes, vacunaciones y movimientos, y deshabilita las RPC antiguas de vacunación e ingreso de stock. Los flujos conectados que dependan de esas escrituras quedarían bloqueados. Se preservaron las restricciones del candidato y se verificaron sus privilegios en PostgreSQL. Antes de promoverlo, Administración y Ciudadanía deben acordar las RPC sustitutas, probar los recorridos y validar permisos y reversión. La app heredada no se usa para certificar esos flujos.

## Contrato entre Operación, Motor y Flutter

1. Se confirmó una dosis mediante Auth y la RPC real del Supabase local. Se reintentó la misma confirmación y la consulta candidata devolvió una sola dosis por fecha boliviana, sede y vacuna, marcada `partial`. El resultado expone solo conteos, identificadores de sede y vacuna, y marcas de tiempo técnicas. Un PostgreSQL independiente comprobó que los registros de la vía anterior quedan fuera y que los registros tardíos y los días sin reporte se distinguen.
2. La salida candidata es evidencia parcial de SAL-07. Para publicar filas v1 faltan el cierre verificable de la jornada, la distinción entre cero confirmado y ausencia, versiones y disponibilidad histórica, y una identidad de lectura acotada. El identificador canónico y su relación con producto y presentación deben acordarse, al igual que los compromisos de cita, el aforo y los eventos de llegada. [Contrato de agregado y consumo](../../predictive-engine/contracts/README.md)
3. El API Python combina una identidad con permiso y sede, un candidato exacto y el registro de aprobación. Flutter valida el formato compartido de la respuesta y el estado de disponibilidad. El contrato no equivale a una integración en red. El esquema de perfiles admite Administrador, Personal de salud y Ciudadano. Falta acordar el rol de Coordinación del piloto y la definición de `forecast:read` en la plataforma conectada. [Esquema de perfiles](../../../supabase/migrations/20261012194000_esquema_inicial.sql)

## Revisión de seguridad y migraciones

- El esquema base, la semilla y la configuración Supabase versionados coinciden con `origin/main`. Los cinco candidatos se cargaron en orden sobre el esquema inicial de una instancia nueva. Falta probar una actualización y su reversión con un conjunto representativo autorizado, revisar bloqueos de DDL y acordar una ventana de mantenimiento.
- Los candidatos aíslan tablas con RLS y permisos explícitos. PostgREST publica los esquemas `public` y `graphql_public`. Las funciones privilegiadas revisadas fijan `search_path` y las fachadas RPC acotan el acceso. Se comprobaron RPC anónima rechazada, mutación directa rechazada, lectura de pacientes por sede en SQL y falta de privilegios de `anon` y `authenticated` sobre confirmaciones y asignaciones privadas.
- El verificador usa el rol administrador de la instancia desechable para inspeccionar agregados y privilegios. Para operación se necesita una identidad de servicio con acceso mínimo al agregado, auditoría y rotación. Falta revisar la política heredada de lectura general de perfiles por personal, el alcance por sede de los módulos restantes y la matriz de permisos de cada función privilegiada.
- El registro de aprobaciones funciona como archivo SQLite privado de un solo host. Se requieren respaldo y restauración probados, identidad verificable del aprobador y un registro compartido si el servicio replica instancias. Las fixtures sanitarias de la integración llevan marcas TEST. No se cargaron registros de establecimientos reales ni costos de producción.

## Evidencia ejecutada

| Prueba | Resultado local |
| --- | --- |
| Flutter | 132 pruebas, incluyendo 22 de captura. Análisis sin incidencias. Compilaciones web conectada y demo exitosas. |
| Navegador Chromium | 5 pruebas de widgets operativos en Brave, incluidas respuestas vacías, recuperación de borrador y permisos por rol. |
| Python | 42 pruebas, incluidas aprobación, contratos, predicciones y planificación. |
| PostgreSQL | 17.11 en Supabase y un clúster local independiente para cobertura. Pasaron instalación ordenada, pruebas secuenciales, concurrencia, registros tardíos y exclusión de la vía anterior. |
| Supabase local | CLI 3.1.0, Auth y PostgREST reales. Pasaron confirmación y reintento, permisos, reposición, protocolo, no vacunación, conciliación y agregado parcial. |

Los mosaicos de OpenStreetMap no cargaron en el motor de pruebas y Flutter emitió el aviso de fuente CupertinoIcons en la compilación. La suite de capturas regenera PNG. Se inspeccionó la vista predictiva renderizada y se descartaron las diferencias de imágenes generadas por el runner. Los flujos de [Operación en CI](../../../.github/workflows/healthcare-operations-tests.yml) y del [Motor en CI](../../../.github/workflows/predictive-engine.yml) también se ejecutan al publicar `integration/testing`.

## Reproducir en local

Empezar en la raíz del worktree de integración. Este ejemplo usa un proyecto Supabase independiente y puertos distintos de los predeterminados. Ejecutar una vez por instancia nueva. La semilla y las contraseñas usadas por el smoke test pertenecen a la instancia de prueba.

```bash
(
set -euo pipefail
integration_tmp=$(mktemp -d /tmp/vacunaplus-integration.XXXXXX)
cp -R supabase "$integration_tmp/"
sed -i -e 's/"vacunaplus"/"vacunaplus-integration-testing"/' \
  -e 's/5432\([0-9]\)/5532\1/g' "$integration_tmp/supabase/config.toml"
trap 'supabase stop --workdir "$integration_tmp"' EXIT
supabase start --workdir "$integration_tmp"
export VACUNAPLUS_TEST_DB_PORT=55322 VACUNAPLUS_TEST_API_PORT=55321
integration_db=postgresql://postgres:postgres@127.0.0.1:55322/postgres
for file in operacion_vacunacion_candidata piloto_interfaz logistica_protocolos_candidata \
  panel_logistico jornada_candidata pruebas_operacion; do
  psql "$integration_db" -X -v ON_ERROR_STOP=1 -f "docs/healthcare-operations/sql/$file.sql"
done
python3 docs/healthcare-operations/sql/pruebas_concurrencia.py
psql "$integration_db" -X -v ON_ERROR_STOP=1 -f docs/healthcare-operations/sql/datos_piloto_local.sql
set -a
source <(supabase status --workdir "$integration_tmp" -o env)
set +a
python3 docs/healthcare-operations/sql/pruebas_api_local.py
python3 docs/integration/testing/verify_aggregate.py
)
```

```bash
bash docs/predictive-engine/sql/validar_cobertura_local.sh \
  docs/healthcare-operations/sql/operacion_vacunacion_candidata.sql
python -m pip install -r ml/requirements.txt
python -m unittest discover -s ml/tests -q
cd app
flutter pub get
flutter analyze
flutter test
flutter test --platform chrome test/operational_vaccination_screen_test.dart \
  test/operational_logistics_screen_test.dart
flutter build web --no-web-resources-cdn
flutter build web --no-web-resources-cdn --dart-define=VACUNAPLUS_DEMO=true
```
