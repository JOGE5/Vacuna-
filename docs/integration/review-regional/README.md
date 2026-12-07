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

## Evidencia obtenida

- **Flutter.** Pasaron 114 pruebas funcionales, incluidas las administrativas de la rama regional. El analizador terminó sin incidencias. La compilación web conectada fue exitosa. Se observó el aviso de CupertinoIcons en compilación y HTTP 400 para los mosaicos de mapas en el runner de widgets.
- **Chromium.** Tres escenarios pasaron contra Flutter y Supabase local. Se verificaron bloqueo anónimo, coordinación en tres anchos, CSV, rutas sanitarias y predictivas, y cierre de sesión seguido de recarga.
- **PostgreSQL y Supabase.** Arranque y reinicio local con el árbol unificado. Pasaron las suites SQL regional y sanitaria. Dos conexiones reales disputaron la última dosis. Una confirmó y el saldo quedó en cero.
- **HTTP y seguridad.** Se comprobó acceso con tokens reales y TOTP, invitación local con verificación del origen y detección de duplicados, confirmación del correo con el buzón local y activación del perfil, baja con un token anterior y rechazo de acceso fuera de sede. Aprobación y despacho no variaron el stock. La recepción parcial y el reintento conservaron un solo registro y dejaron fuera del saldo las dosis retenidas.
- **Motor.** Pasaron 42 pruebas de Python 3.14. Tras confirmar y reintentar por PostgREST, la consulta SQL devolvió una dosis canónica con estado `partial`. El panel regional usa esas confirmaciones para su conteo. El contrato de publicación permanece pendiente.
- **Credenciales.** Gitleaks 8.28.0 examinó 84 commits hasta `041e0a8` y el bundle regional conectado sin detectar coincidencias. Se usaron la clave publicable local y cuentas sintéticas. El informe no acredita el historial fuera de la rama ni una política de rotación de producción.

### Matriz de aceptación administrativa

| Caso original | Evidencia integrada |
| --- | --- |
| CP-A01 | Chromium verifica la ruta privada anónima y su recarga. |
| CP-A02 | PostgREST rechaza el resumen a un ciudadano con token real. |
| CP-A03–04 | Proyección del Responsable devuelve su sede. Consultas clínicas y reposición fuera de esa sede se rechazan. |
| CP-A05 | PostgREST rechaza actualizar el rol directamente. Cambiar metadata mediante Auth no cambia el rol resuelto en PostgreSQL. |
| CP-A06–07 | La función rechaza al Coordinador y al Administrador AAL1. Administrador AAL2 invita, el enlace llega al buzón local y el titular activa su cuenta y asignación. |
| CP-A08–09 | Se rechazan autoasignación privilegiada y cambios sensibles con AAL1. Auth emite AAL2 tras el desafío TOTP real. |
| CP-A10 | El duplicado se rechaza por HTTP. La recuperación después de una caída entre Auth y SQL depende del procedimiento de reconciliación, que queda por ensayar. |
| CP-A11–12 | Se rechaza el token anterior en operaciones tras desactivar la cuenta. No hay RPC que desactive a otro administrador o al propio administrador. Revocación de refresh y recuperación del último administrador quedan pendientes. |
| CP-A13 | La suite de navegador verifica cierre y reapertura en un documento nuevo. Caducidad natural y recuperación de sesión requieren una prueba adicional. |
| CP-A14–15 | Escaneo redactado de historial y artefacto. Auditoría restringida y sin correo, tokens ni secretos en la salida examinada. |
| CP-A16 | Edición acotada de horario verificada y código duplicado rechazado. Renombrado con homónimos y baja integral siguen pendientes. |
| CP-A17 | Filtros de La Paz y El Alto devolvieron el conjunto esperado de sedes sintéticas. Los faltantes de turnos, llegadas y cobertura se mantienen visibles como pendientes. |
| CP-A18 | La misma solicitud se ve en Regional y en Operación. Aprobación idempotente y despacho sin cambio de saldo. Recepción parcial y final con variación de solo las dosis aceptadas. |
| CP-A19 | La prueba en Chromium descarga el CSV agregado. La suite Dart verifica el escape de fórmulas y comillas. |
| CP-A20 | Chromium revisa 360, 768 y 1280 px y navegación de la pestaña de reportes por teclado. Falta auditoría integral de accesibilidad. |
| CP-A21 | 30 solicitudes HTTP seriales del dashboard en local con fixture sintético. p50 de 3,8 ms y p95 de 6,1 ms. Sin objetivo de latencia establecido ni muestra representativa de producción. |
| CP-A22 | Pestaña regional y ruta del motor muestran indisponibilidad. El servicio predictivo conserva validación de aprobación en su suite Python. |

### Bloqueantes de promoción

- Datos autorizados por establecimiento, identidad de servicio con permisos acotados y conexión del panel al API de pronóstico aprobado.
- Acuerdo con Ciudadanía sobre proyección de campañas, citas, cupos y compromisos. Cierre de campañas y baja de sedes requieren comprobar el impacto en esos recursos.
- Reconciliación y restauración en un entorno autorizado con histórico representativo. La prueba de invitación usa el buzón local e identidad de correo. SMTP, OAuth externo, expiración y recuperación de MFA siguen pendientes.
- Medición con volúmenes acordados, ensayos de fallos entre servicios y pruebas de accesibilidad más allá de la navegación examinada.
