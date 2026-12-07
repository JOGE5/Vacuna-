# Candidata de integración de VacunaPlus

`integration/review-final` deriva de `origin/integration/review-regional` en `f5a306c`. Integra Ciudadanía y su Design System desde `5a4d5ab` y conserva Operación, Regional y Motor. El recorrido local usa los mismos IDs de sede, vacuna y cita y guarda la atención sanitaria y su consumo de stock en PostgreSQL. Los datos usados en esta revisión son sintéticos.

- [Decisiones, conflictos y resoluciones](decisiones.md)
- [Matriz de funcionalidades](funcionalidades.md)
- [Matriz de pruebas y evidencia de ejecución](pruebas.md)
- [Seguridad y procedencia](seguridad.md)
- [Comparación visual y capturas](visual.md)

## Bloqueantes para promover

- **Directorio real.** `datos/centros_verificacion.csv` solo contiene cabecera. Hacen falta identificadores, fuentes, fecha de verificación, autorización de fotos y confirmación del servicio.
- **Pronóstico.** La consulta SQL que enlaza salud y Motor todavía entrega evidencia parcial. Faltan el agregado diario completo y autorizado, el transporte con identidad por sede y la publicación con aprobación vigente. La web indica indisponibilidad.
- **Operación sanitaria.** El cupo de agenda es capacidad de atención. Las existencias se comprueban al reservar y al aplicar. Falta una política aprobada de compromiso de dosis, reprogramación masiva, cierre de sede o campaña y reconciliación de histórico. No se modifican los cupos o citas existentes al cambiar una plantilla semanal.
- **Gestión y seguridad.** La agenda conectada permite registrar llegada y preparar la vacunación de una cita. La interfaz de edición integral de campañas y el registro de no vacunación enlazado desde agenda requieren completar sus recorridos. Las RPC mantienen las validaciones correspondientes. Quedan OAuth externo, recuperación de MFA, restauración con histórico autorizado y publicación de fotos.
- **Validación operativa.** Quedan datos longitudinales, prueba de restauración, volumen representativo, accesibilidad móvil nativa y revisión institucional. La rama es una candidata local para auditoría.

## Levantar en una instancia desechable

Desde la raíz, crear un proyecto distinto de cualquier instalación local existente. El bloque usa API `58321`, PostgreSQL `58322` y buzón `58324`.

```bash
review_tmp=$(mktemp -d /tmp/vacunaplus-final.XXXXXX)
chmod 700 "$review_tmp"
mkdir "$review_tmp/supabase"
cp -R supabase/{config.toml,migrations,seed.sql,functions} "$review_tmp/supabase/"
sed -i -e 's/project_id = "vacunaplus"/project_id = "vacunaplus-review-final"/' \
  -e 's/5432\([0-9]\)/5832\1/g' "$review_tmp/supabase/config.toml"
supabase start --workdir "$review_tmp"
db=postgresql://postgres:postgres@127.0.0.1:58322/postgres
export VACUNAPLUS_TEST_API_PORT=58321 VACUNAPLUS_TEST_DB_PORT=58322 VACUNAPLUS_TEST_MAIL_PORT=58324
for file in supabase/tests/citizen_citas.sql docs/healthcare-operations/sql/pruebas_operacion.sql \
  docs/healthcare-operations/sql/datos_piloto_local.sql supabase/tests/fixture_regional_local.sql \
  supabase/tests/regional_policy_checks.sql; do
  psql "$db" -X -v ON_ERROR_STOP=1 -f "$file" || exit
done
VACUNAPLUS_TEST_DB_PORT=58322 python3 docs/healthcare-operations/sql/pruebas_concurrencia.py
DB="$db" python3 scripts/citizen/prueba_ultimo_cupo.py --rondas 4 --clientes 4
```

Para la prueba de correo, crear un archivo local con `REGIONAL_WEB_ORIGIN=http://127.0.0.1:41287` y ejecutar `supabase functions serve regional-invite --workdir "$review_tmp" --env-file "$review_tmp/edge.env"` en otra terminal. La prueba de invitación usa el buzón del proyecto local. El fixture del recorrido de cita se carga justo antes del HTTP porque crea una franja próxima.

```bash
export PUBLISHABLE_KEY=$(supabase status --workdir "$review_tmp" -o json | jq -r '.PUBLISHABLE_KEY // .ANON_KEY')
export VACUNAPLUS_TEST_FINAL=1 VACUNAPLUS_TEST_INVITE=1
psql "$db" -X -v ON_ERROR_STOP=1 -f supabase/tests/fixture_final_local.sql
python3 supabase/tests/regional_http.py
python3 docs/integration/testing/verify_aggregate.py
psql "$db" -X -v ON_ERROR_STOP=1 -f supabase/tests/final_security.sql
```

Para verificar Dart contra Supabase, pasar al proceso de pruebas `SUPABASE_LOCAL_URL=http://127.0.0.1:58321` y `SUPABASE_LOCAL_KEY="$PUBLISHABLE_KEY"`. Ejecutar desde `app` `flutter pub get`, `flutter analyze` y `flutter test`. La suite de Python requiere 3.14 y las versiones de `ml/requirements.txt`.

Para correr Chromium, servir dos builds web locales en puertos distintos. La configuración de [GitHub Actions](../../../.github/workflows/healthcare-operations-tests.yml) reproduce la secuencia. El build conectado usa la URL de loopback, la clave publicable y `VACUNAPLUS_OPERATIONS_PILOT=true`. El otro usa `VACUNAPLUS_DEMO=true`. Los perfiles de `supabase/seed.sql` y `supabase/tests/fixture_regional_local.sql` son cuentas de prueba. Para repetir el recorrido de MFA y la invitación, preparar una instancia nueva. Los comandos de red tienen como destino únicamente esa instancia.

Para abrir los enlaces de la galería, servir el demo en `127.0.0.1:58482` y el build conectado en `127.0.0.1:41287`. Desde esta carpeta, `python3 -m http.server 58483 --bind 127.0.0.1` permite abrir la galería en `http://127.0.0.1:58483/evidencias/`.
