# Entrega técnica para revisión — gestión operativa VacunaPlus

Fecha: 7 de diciembre de 2026. Rama: feature/healthcare-operations. Base main: d1d549e5fe78f615daf7bcde126cfbc9919101e9. **Piloto local sintético, no aprobado para producción.** No se ha creado infraestructura de pago ni aplicado migraciones remotas. La rama principal sigue intacta. No hay rama integration/testing en el repositorio al verificar.

## Evidencia ejecutada

Código probado: b2df1712eb0b87e962978e9b667b23df8648f3d7.
[GitHub Actions ejecución 27](https://github.com/JOGE5/Vacuna-/actions/runs/47756376533): los tres trabajos finalizaron con éxito.
- PostgreSQL: candidato, pruebas secuenciales y dos conexiones concurrentes.
- API: Auth real y RPC HTTP local, vacunación, reintentos, permiso, protocolo, reposición, no vacunación y conciliación.
- Flutter: análisis sin incidencias, 4 pruebas específicas del adaptador, 124 pruebas en suite completa (las 4 están incluidas), compilación web aprobada.

La ejecución [28](https://github.com/JOGE5/Vacuna-/actions/runs/47756672701) añade pruebas del panel y ejecución de widgets en Chrome, para el commit 6e47ffd7d1278695ef4214b0070ba6ea583d76bc. Su resultado debe consultarse antes de declarar aprobación de dichas pruebas. El código funcional no cambia entre esos dos commits, solo pruebas y CI.

## Alcance por requisito

| ID | Resultado de revisión |
|---|---|
| SAL-01 | Piloto persistente con IDs, atención, operación atómica, movimiento, confirmación y recuperación de borrador; probado en SQL y API. Solo jornadas actuales y campaña activa, sin cita ciudadana ni validación clínica aprobada. |
| SAL-02 | Autorización de operador y paciente por sede, lotes y producto aprobados, RLS de lectura y revocación de mutación directa en candidato; probado. Falta revisión integral de permisos compartidos, alta de asignaciones y deduplicación clínica entre atenciones. |
| SAL-03 | FEFO por sede/producto/presentación, vencimiento y desempate por ID; probado con datos sintéticos. No certifica aptitud física, ni gestiona compromiso de stock. |
| SAL-04 | Movimientos de entrada/salida con IDs, actor, unidad, referencia y hora; probado. Correcciones compensatorias y devolución pendiente. |
| SAL-05 | Catálogo versionado y consulta de protocolos aprobados; probado. No hay documentos oficiales locales revisados, alta/publicación administrativa por UI ni asociación histórica de versión de protocolo con cada aplicación. |
| SAL-06 | Solicitud, aprobación/rechazo, despacho externo, recepción parcial/total, conciliación de cantidades, referencias de reintento; probado. UI piloto y casos de panel; falta revisión del ciclo completo en navegador real, traslados internos, alta de lotes y liberación de retenidos. |
| SAL-07 | Propuesta documentada, no acordada con ciudadanía/ML/coordinación; faltan compromisos, cupos, IDs y agregados acordados. |
| SAL-08 | Panel del servidor, inventario, alertas básicas y estados de carga/error; piloto parcial, faltan agenda y Design System compartido. |
| SAL-09 | Atención persistente con apertura/cierre durante operación, pero no cola completa ni integración de citas; pendiente. |
| SAL-10 | Validación de campaña activa y fecha; gestión integral de estados y citas afectadas pendiente de coordinación. |
| SAL-11 | Cálculo manual de umbral y posición con parámetros explícitos, sin datos inventados; probado como cálculo. No automatiza estimación de consumo ni compromiso. |
| SAL-12 | No vacunación por motivo versionado aprobado, sin descuento de inventario; probado en SQL y HTTP con motivo sintético. |
| SAL-13 | Apertura y conciliación al corte por lote con conteo y motivo, sin ajuste automático; probado. No equivale a cierre completo de jornada/sede ni impide movimientos posteriores. |

## Matriz de aceptación

| Caso | Evidencia / estado |
|---|---|
| CP-S01 | SQL y API: evento, salida, saldo y atención confirmados; aprobado en piloto. |
| CP-S02 | Trigger sintético induce fallo de movimiento, rollback total; aprobado. |
| CP-S03 | Dos conexiones reales, una confirmación y una salida, saldo cero; aprobado. |
| CP-S04 | Reintento y payload distinto; aprobado. |
| CP-S05 | Lote ajeno, retenido y agotado; aprobado para casos ejecutados; falta ampliar matriz de vencido/retirado/presentación incompatible. |
| CP-S06 | FEFO, lote retenido excluido y desempate; aprobado en fixture. |
| CP-S07/08 | Recepción parcial/total, reintento y exceso; aprobado. |
| CP-S09 | Sede ajena, paciente ajeno, anónimo y mutación directa en SQL/API; aprobado para matriz ejecutada. |
| CP-S10 | No vacunación y reintento sin cambio de inventario; aprobado. |
| CP-S11 | Relaciones por ID en esquema, falta prueba específica de renombrado. |
| CP-S12 | Protocolo no aprobado oculto; aprobado; historial de versión clínica por vacunación pendiente. |
| CP-S13 | Cambio de campaña/cupo con citas existentes; pendiente. |
| CP-S14 | Timeout simulado en widget, recuperación API y reintento SQL; aprobado en casos ejecutados. Falta prueba con pérdida real de red en navegador. |
| CP-S15 | Conciliación al corte y motivo de diferencia; aprobado para el escenario ejecutado. |
| CP-S16 | Medición p50/p95 y comparación de volumen; pendiente. |
| CP-S17 | Widget tests y compilación web; revisión Chrome específica en ejecución 28. Falta accesibilidad completa, escalado, pruebas manuales y móvil. |
| CP-S18 | Proyección filtra lotes no habilitados, agotados y productos no aprobados; falta integrar disponibilidad/citas de ciudadanía. |

## Cómo revisar y reproducir

- [Guía local](piloto-local.md), SQL candidato en sql/, código Flutter y CI.
- Ejecutar exclusivamente en Supabase local desechable con datos TEST.
- Candidato SQL está fuera de supabase/migrations para evitar aplicación automática; generar migración tras acuerdo y revisión. No desplegar en producción, no usar datos reales, no usar claves privilegiadas en Flutter.
- Los documentos de referencia del equipo siguen disponibles en [carpeta de área](https://drive.google.com/drive/folders/1McW8yMP2O7aylgeqR9uyZK03jVv0teVf). No se han incorporado protocolos clínicos inventados ni se afirma aprobación sanitaria.

## Bloqueos para PR e integración

1. El responsable de integración debe indicar/crear integration/testing; no abrir PR hacia main en contra del flujo acordado.
2. Coordinar esquema con administración y ciudadanía (roles, asignaciones, compromisos/cupos, ciclo de campaña, cita y atención); verificar que otros módulos no puedan eludir invariantes. El piloto bloquea deliberadamente guardados ficticios de inventario/vacunación conectados fuera del entorno local.
3. Validar catálogo y documentación sanitaria real con responsables. Completar alta de lotes, retenciones, correcciones compensatorias y unicidad clínica antes de uso real.
4. Medir rendimiento, accesibilidad, recorrido navegador real con API y regresiones cruzadas; después aprobar migración. No confundir éxito de pruebas sintéticas con habilitación clínica.

## Resumen para defensa

El aporte implementa un piloto de operación sanitaria con integridad transaccional, trazabilidad de inventario, FEFO por producto/presentación, reposición externa controlada, consulta de documentos aprobados y registro de no vacunación/conciliación. La prueba crítica de última dosis se ejecutó con dos conexiones reales: una confirmó, una fue rechazada y el saldo quedó en cero. La API local real también fue verificada. El alcance no implica operación clínica autorizada ni integración de todo VacunaPlus.
