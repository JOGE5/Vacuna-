> Esta entrega original corresponde a `c6dbd07`. La [revisión regional integrada](../integration/review-regional/README.md) usa el registro sanitario único y adjunta sus pruebas locales.

# VacunaPlus — Coordinación regional v2

Actualización incremental para el clon existente, basada en el ZIP original y los cinco documentos de Drive. No es una certificación ni una entrega validada para producción. No se ha accedido a una base remota, enviado correos reales ni modificado GitHub.

## Windows: dos recorridos separados

Detener Flutter (`q`), guardar cambios propios, verificar `git branch --show-current` y `git status`, extraer el ZIP en la raíz de `Vacuna-` (no en `app`). No reemplazar cambios de otros integrantes sin revisarlos.

### Demo local sin servidor

```powershell
cd $HOME\Desktop\Vacuna-\app
flutter pub get
flutter run -d chrome --web-port 41287 --dart-define=VACUNAPLUS_DEMO=true
```

Carlos Rojas: `carlos.rojas@example.com`, `admin123` (solo demo). Ana Torres: `ana.torres@example.com`, `salud123` (personal demo original). Elena conserva su baja original. Carlos abre el nuevo panel y puede alternar coordinación e identidades. La demo usa los fixtures originales, una sede El Alto sintética y solicitudes/alertas de prueba. Las altas ficticias deben usar `@example.com`; el titular se simula con una contraseña ficticia de 12 caracteres, puede iniciar sesión y la baja bloquea acceso posterior. Los cambios son en memoria, se conservan al cambiar de pantalla o cerrar sesión dentro de la ejecución, no al reiniciar. No se envía correo ni se conectan secretos a la red en demo. No introducir datos reales. No publicar un build demo en producción.

### Supabase conectado, local/staging autorizado

Requiere Docker Desktop, Node y Supabase CLI, además de Flutter. La base original no tiene reservas persistentes, cobertura poblacional, lotes retenidos ni contrato ML. Las migraciones propuestas restringen operaciones antiguas sin alcance; la integración de esas operaciones clínicas y ciudadanas es responsabilidad compartida y debe acordarse antes de merge. No ejecutar contra producción. Usar un entorno local desechable; `db reset --local` borra datos locales, confirmar antes. No ejecutar `supabase link` ni `db push`.

```powershell
cd $HOME\Desktop\Vacuna-
npx supabase start
npx supabase status
```

Si es un entorno nuevo desechable y se necesita reaplicar las migraciones y seed, `npx supabase db reset --local`. Aplicar `supabase/tests/fixture_regional_local.sql` en Studio local; asigna las cuentas de seed a sedes sintéticas y a Ana como coordinadora. Carlos sigue siendo administrador. Los datos de seed son sintéticos aun cuando las consultas sean reales. No usar credenciales demo en una instancia operativa.

En otra terminal (raíz):

```powershell
Set-Content -Path .regional-functions.env -Value 'REGIONAL_WEB_ORIGIN=http://localhost:41287'
npx supabase functions serve regional-invite --env-file .regional-functions.env
```

El archivo de ejemplo contiene únicamente un origen permitido; las claves privilegiadas son variables de entorno del servidor gestionadas por Supabase. No copiar la service_role a Flutter. Si la URL del navegador es 127.0.0.1 en vez de localhost, configurar el origen exacto y el redirect de Auth correspondiente. En staging configurar SMTP, redirects HTTPS, TOTP y la función con su origen autorizado. Revisar cualquier fallo de invitación en `regional_invitaciones`, estado Revision/Reservada, con el responsable de Auth; no eliminar usuarios automáticamente por correo. No reintentar ciegamente. Para evitar acceso privilegiado, la cuenta pendiente tiene perfil y membresía inactivos hasta aceptación y configuración de contraseña. La recuperación usa el flujo de Auth; recuperación de MFA y acceso del último admin requieren política institucional.

En otra terminal:

```powershell
cd $HOME\Desktop\Vacuna-\app
flutter pub get
flutter run -d chrome --web-port 41287 --dart-define=SUPABASE_URL=http://127.0.0.1:54321 --dart-define=SUPABASE_PUBLISHABLE_KEY=REEMPLAZAR_CLAVE_PUBLICABLE_LOCAL
```

Usar la clave anon/publicable de `supabase status`, nunca secret/service_role. Alternativa: `scripts/regional/conectado.ps1` desde PowerShell con los parámetros Url y PublishableKey. El URL de producción original se rechaza deliberadamente. En local, Auth dispone de buzón de pruebas según `supabase status`; usarlo para invitación y recuperación. Enrolar el TOTP de cuentas sintéticas, verificar y conservar un segundo factor para recuperación autorizada. Administrador no hereda coordinación ni acceso clínico. Coordinación solo opera sedes asignadas; responsable de sede puede solicitar/recibir con MFA. Una recepción usa un lote existente compatible y es transaccional. La aprobación y despacho no cambian stock. No se inventan pronósticos: el área ML debe publicar resultados validados en `regional_pronosticos` mediante integración de servidor aprobada.

## Evidencia y límites

Se ejecutó el laboratorio oficial Python (16/16). Se añadieron pruebas Dart y SQL y scripts de validación, **sin ejecución** por falta de Flutter/Dart, Docker, PostgreSQL y Supabase CLI en este entorno. Las 22 pruebas obligatorias de integración siguen no verificadas. No afirmar compilación, seguridad ni funcionamiento completo hasta correrlas. El escaneo Gitleaks, tiempos p50/p95, pruebas de UI, tokens HTTP reales y revisión de Storage están pendientes. Tampoco hay fuente real de turnos ni cobertura, ni contrato aprobado de stock retenido o ML. Directorio edita horarios, municipio y código; alta y baja integral con revisión de impacto, asignación territorial múltiple, recuperación autorizada de MFA, reconciliación operativa y PDF requieren completar/revisar integración. No se habilita una baja de sede que pueda dejar citas o inventario incoherentes. Las rutas heredadas conectadas no se habilitan con datos locales. Ver PRUEBAS.csv y REQUISITOS.csv.

Ejecutar `flutter analyze`, `flutter test`, `flutter build web --release` con defines apropiados, `supabase/tests/regional_policy_checks.sql` en local y pruebas Auth reales; revisar historial y build con Gitleaks redactado. Comparar con documentación del equipo. No fusionar a main hasta aprobar controles y contrato compartido. Para subir código únicamente a tu rama existente: `git status`, revisar diff, agregar rutas específicas, commit, `git push -u origin feature/regional-management` (ajustar al nombre real de tu rama). No incluir .env, claves, build ni datos sanitarios.
