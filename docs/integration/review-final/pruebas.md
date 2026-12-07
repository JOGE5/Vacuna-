# Matriz de pruebas ejecutadas

| Verificación | Evidencia local |
| --- | --- |
| Flutter 3.44.9 | `flutter analyze` limpio. 219 pruebas en la suite completa con variables del Supabase local, incluidas las cuatro pruebas ciudadanas de Dart contra PostgREST. |
| Builds Flutter | Compilación web tanto de demo como conectada. Flutter emitió el aviso conocido sobre CupertinoIcons. |
| Motor Python 3.14 | 42 pruebas de modelo, contratos, aprobación, planificación y simulación. El directorio `ml/` coincide con la referencia regional. |
| PostgreSQL y migraciones | Inicio y reinicio de una base Supabase independiente. Pasaron esquema base, cinco migraciones sanitarias, cuatro regionales, ciudadanía y puente de atención. |
| SQL | Pasaron pruebas sanitarias, regionales, ciudadanas y auditoría de Storage y agregados. El expediente confirmado resultó en una cita, una llegada y una dosis para Coordinación al asignar la sede. La misma consulta quedó denegada antes de asignarla. |
| GoTrue, PostgREST y MFA | Sesiones reales, promoción AAL1 a AAL2 con TOTP, invitación, correo local y activación, baja con token anterior, campaña autorizada, denegación de operaciones entre sedes incluso con AAL2. |
| Última dosis | Dos conexiones PostgreSQL. Una confirmó, una fue rechazada, una salida de inventario y saldo cero. |
| Último cupo | Cuatro rondas de cuatro conexiones. Cuatro confirmaciones y doce rechazos por cupo. Cuatro rondas adicionales con la misma clave concurrente conservaron una sola cita por ronda. |
| Citas y atención | Reserva, reintento y discrepancia de identidad, titular ajeno, reprogramación con carga anterior preservada, cancelación idempotente, llegada y cierre por vacuna. Se verificó una salida de stock tras el reintento. |
| Reposición | Regional y clínica observaron el mismo UUID. Aprobar y despachar conservaron el saldo. Recepción parcial y final incrementaron solo las dosis aceptadas. |
| Evidencia predictiva | La consulta de cobertura devuelve una dosis canónica con calidad `partial` para su fixture y diferencia las confirmaciones de registros heredados. La web conectada conserva indisponibilidad. |
| Navegador | Seis escenarios de Chromium contra el build conectado y Supabase local, en dos suites (8 aprobaciones en el reporte de Node). Se comprobaron guardas, contexto por rol, CSV, cierre de sesión, teclado y dimensiones. Una sesión separada en el build demo abrió el gráfico y simulador desde Coordinación. [Evidencia visual](visual.md) |
| Gitleaks | Los dos builds web completaron el escaneo sin hallazgos. En 91 commits del historial integrado se revisó una alerta de `generic-api-key` en `b833b2a`: el literal `citizen_pending_reservation_v1` identifica una entrada de SharedPreferences y se conserva para borrar datos persistidos por la versión anterior. Se clasificó como falso positivo. |

La muestra HTTP local del resumen regional fue de 30 llamadas seriales, p50 de 3,1 ms y p95 de 4,6 ms. Son mediciones de una instancia local con datos sintéticos. [Extracto de ejecución](evidencias/ejecucion.txt)

El motor de widgets no pudo descargar mosaicos de OSM y la verificación de navegador bloqueó tráfico externo. Se probaron los estados de ausencia en vez de usar mapas o fotografías ficticias de establecimientos reales. Google OAuth, rotación real de sesión, móvil nativo y recuperación ante caída prolongada quedan fuera de la evidencia.

La primera ejecución de CI cargó los fixtures regionales antes de las pruebas ciudadanas. Esos datos comparten el catálogo y uno de sus perfiles coincidía con el UUID fijo de una prueba. La prueba ahora comprueba los cuatro centros ciudadanos por nombre y la protección de los datos pendientes. También crea el identificador del tercer titular dentro de su transacción. La secuencia corregida pasó en una base desechable con ambos grupos de fixtures. [Primera ejecución de CI](https://github.com/JOGE5/Vacuna-/actions/runs/47944741586)
