# Integración con operaciones sanitarias y aprobación

Se revisó la rama sanitaria `84b22a492207d46ef982de7370a6c9c613e54bed`. La confirmación escribe atómicamente la aplicación, el movimiento de salida, la atención y la fila de idempotencia. La relación única `operaciones_privadas.operaciones_vacunacion.vacunacion_id` permite contar aplicaciones confirmadas del piloto sin leer solicitudes, motivos clínicos, pacientes ni lotes individuales. La lectura candidata [aplicaciones_confirmadas_sede.sql](../sql/aplicaciones_confirmadas_sede.sql) realiza ese agregado en una transacción de solo lectura. Las aplicaciones de la vía anterior requieren procedencia y conciliación propia. El instante de inserción es informativo. El sello fiable de disponibilidad se registra al publicar la instantánea, después de confirmar el agregado.

| Indicador | Propietario y fuente | Condición de publicación |
| --- | --- | --- |
| Dosis aplicadas | Operación, aplicación confirmada canónica | Agrupar por `fecha, centro_id, vacuna_id`. Conciliar con cierre de jornada. Un cambio posterior genera una revisión. |
| Dosis solicitadas y citas | Ciudadanía, eventos de solicitud y cita | Deduplicación por reglas del servicio, fechas locales y cambios de estado con corte. Las citas confirmadas son personas/citas, según la métrica acordada. |
| Llegadas y no vacunación | Operación, eventos de llegada y resolución de atención | Mantener edad e identidad fuera del agregado predictivo. El evento de no vacunación no descuenta dosis. |
| Stock y capacidad | Logística, proyección por sede y vacuna al mismo corte | Confirmar saldo utilizable, compromisos, recepción, unidades y capacidad prevista. Un corte por lote no certifica cierre completo de sede. |

La extracción queda rotulada `partial` hasta que la sede reconcilie apertura y cierre, confirme ceros y verifique la completitud. Los días ausentes permanecen nulos. La publicación interna entrega `available_at` de primera disponibilidad, `version`, fuente y calidad. El exportador operativo debe usar una identidad de servidor de lectura mínima autorizada por Sede y Administración. La consulta candidata se queda fuera de migraciones automáticas.

## Control de publicación del modelo

1. Evaluar un corte fuera de muestra en agregados observados de la sede y serie exactas. Registrar horizonte, objetivo, fuente, versión, tamaño de muestra y MAE de la referencia sobre las mismas fechas. Guardar el informe con SHA-256.
2. Operación y coordinación fijan los criterios de cobertura, muestra y mejora antes de evaluar. `ReviewCriteria.assess` declara elegibilidad para revisión. Los benchmarks nacional, municipal y sintético de esta rama carecen del alcance requerido para aprobar un pronóstico de sede.
3. Un registro de servidor conserva una decisión explícita con revisor autenticado, fecha de evaluación, alcance, vencimiento y posible revocación. El repositorio de aprobaciones es una dependencia distinta del repositorio de pronósticos. El host autenticado controla quién puede escribir decisiones.
4. `GET /api/v1/predictions` compara sede, serie, versión, métrica, fuente y horizonte con la decisión. Un modelo sin aprobación, vencido o revocado queda `unavailable` y su valor permanece oculto. La huella de evidencia acompaña el resultado validado y la vigencia devuelta termina como máximo cuando vence esa aprobación. La evidencia no aprobada se conserva para investigación. El piloto de Flutter usa un artefacto sintético local y un rótulo propio. El modo conectado muestra el estado sin pronósticos aprobados.

Los intervalos y alertas de la fase exploratoria forman parte de la evidencia. Publicar un intervalo operativo requeriría un criterio de cobertura y ancho específico por horizonte, revisión humana y permisos. La interfaz de revisión, el almacenamiento productivo, la extracción autorizada de un histórico real y el cierre de SAL-07 están pendientes de coordinación.

## Comprobación local

PostgreSQL 18.7 ejecutó la consulta contra el SQL candidato de `84b22a4`, en una base desechable. La prueba cargó cuatro aplicaciones ficticias, marcó una como confirmada por la vía canónica y comprobó que el agregado devolvió una sola dosis parcial. El control anterior de corte también excluyó las dos filas tardías de la cuenta visible. Los roles de la prueba son ficticios.

```bash
candidate=$(mktemp)
git show 84b22a492207d46ef982de7370a6c9c613e54bed:docs/healthcare-operations/sql/operacion_vacunacion_candidata.sql > "$candidate"
bash docs/predictive-engine/sql/validar_cobertura_local.sh "$candidate"
```
