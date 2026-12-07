# Revisión integrada de administración regional

La rama `integration/review-regional` parte de `e5de140` e incorpora `feature/regional-management` en `c6dbd07` mediante el merge `c3fd248`. Se mantiene el diseño regional y sus pantallas de coordinación, identidades, alertas y reportes. La rama de ciudadanía y el trabajo del Design System quedan fuera del merge.

## Decisiones de arquitectura

| Incompatibilidad encontrada | Resolución en esta rama |
| --- | --- |
| Administración y Operación definían asignaciones por sede independientes y políticas sobre las mismas tablas. | `operaciones_privadas.personal_sede` es el vínculo único y verifica perfil activo y asignación vigente. El acceso clínico exige además el rol Personal de salud o Responsable de sede. Coordinación recibe agregados y Administración gestiona identidades con AAL2 y alcance delegado. |
| Reposición regional por vacuna mutaba lotes por su cuenta y duplicaba estados. | Una solicitud UUID y las recepciones viven en el registro sanitario. Regional consulta proyecciones y usa `sal_reposicion` y `sal_reposicion_referencia`. Solicitud por producto/presentación. Coordinación aprueba y despacha en AAL2. Personal y Responsable asignados solicitan y reciben en AAL2. Solo lo aceptado cambia el saldo. Retenidas/rechazadas cuentan para conciliar el despacho. La vista regional traduce `Solicitada` a `Pendiente` para mantener su diseño. |
| Los candidatos sanitarios se cargaban manualmente, mientras la rama regional dependía de un esquema con políticas superpuestas. | El orden local es esquema base, cinco migraciones sanitarias y cuatro regionales adaptadas. Las políticas clínicas permanecen acotadas. Se cierran las escrituras heredadas y el acceso público a la tabla completa de campañas. Para Ciudadanía hace falta una proyección pública autorizada. |
| El guard regional ocultaba las rutas conectadas de vacunación, inventario y predicción. | Se restablecieron las rutas con roles explícitos. El piloto clínico exige host local y bandera. El resto de pantallas conectadas que aún usan datos en memoria se mantiene restringido. El panel regional etiqueta los datos sintéticos cuando usa Supabase local. |
| Una tabla regional podía publicar un pronóstico mediante una bandera ajena al registro del motor. | Coordinación cuenta confirmaciones sanitarias canónicas. La prueba verifica que la confirmación llegue al agregado parcial del motor. La pestaña Predicción enlaza al motor existente y muestra indisponibilidad. Para publicar resultados hacen falta transporte autenticado, permisos de lectura y aprobación vigente del motor. |

Las migraciones de esta rama se probaron sobre una base local nueva. Antes de integrar con una base preexistente hace falta inventariar versiones de esquema, consumidores, datos históricos y asignaciones autorizadas. Si existiera una instalación previa del esquema regional, se necesitaría una migración de reconciliación para comprobar identidades, estados y referencias. Esta rama no presupone que esas tablas estén desplegadas. Se mantienen las restricciones de escritura ante un retroceso.

## Reproducir en una instalación desechable

Usar una instancia Supabase local recién creada a partir de esta rama. El proyecto aplica las migraciones en `supabase/migrations` y carga su semilla. En una terminal en la raíz, preparar las pruebas:

```bash
supabase start
db=postgresql://postgres:postgres@127.0.0.1:54322/postgres
psql "$db" -X -v ON_ERROR_STOP=1 -f docs/healthcare-operations/sql/pruebas_operacion.sql
psql "$db" -X -v ON_ERROR_STOP=1 -f docs/healthcare-operations/sql/datos_piloto_local.sql
psql "$db" -X -v ON_ERROR_STOP=1 -f supabase/tests/fixture_regional_local.sql
psql "$db" -X -v ON_ERROR_STOP=1 -f supabase/tests/regional_policy_checks.sql
python3 docs/healthcare-operations/sql/pruebas_concurrencia.py
```

Para probar la invitación, iniciar en otra terminal `supabase functions serve regional-invite --env-file /ruta/entorno-local`. El archivo contiene `REGIONAL_WEB_ORIGIN=http://127.0.0.1:41287`. Usar el buzón incluido en Supabase local. Exportar únicamente la clave publicable y habilitar `VACUNAPLUS_TEST_INVITE=1` antes de ejecutar:

```bash
export PUBLISHABLE_KEY=CLAVE_PUBLICABLE_LOCAL
export VACUNAPLUS_TEST_INVITE=1
python3 supabase/tests/regional_http.py
python3 docs/integration/testing/verify_aggregate.py
```

La prueba modifica fixtures locales, incluye TOTP y desactiva una cuenta sintética. Para repetirla, crear otra instancia limpia. Se admiten puertos alternativos con `VACUNAPLUS_TEST_API_PORT`, `VACUNAPLUS_TEST_DB_PORT` y `VACUNAPLUS_TEST_MAIL_PORT`, y un redirect autorizado mediante `VACUNAPLUS_TEST_WEB_ORIGIN`. Ejecutar con Python 3.14 las pruebas predictivas de `ml/tests`.

Para la prueba de navegador, compilar Flutter con `SUPABASE_URL` de loopback, la clave publicable y `VACUNAPLUS_OPERATIONS_PILOT=true`. Servir `app/build/web` en `127.0.0.1:41287` y desde la raíz ejecutar `npm ci --prefix tests/regional-browser` y `CHROME_EXECUTABLE=/usr/bin/brave npm test --prefix tests/regional-browser`. El navegador restaura sesiones reales emitidas por GoTrue. El formulario de contraseña y el flujo OAuth externo requieren pruebas adicionales.
