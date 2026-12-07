# Contratos v1 de predicción y planificación

Especificaciones para revisión de Operación Sanitaria y Plataforma Web. El intercambio queda definido en esta rama. Los responsables de cada plataforma autorizan los accesos y el paso a operación.

## Operación entrega el agregado

El [esquema de fila diaria](daily-site-aggregate-v1.schema.json) fija tipos y campos permitidos. La clave lógica es `(local_date, site_id, vaccine_id, source)`. Cada publicación añade `version` y `available_at` UTC con zona explícita. Se preserva la revisión anterior y la hora lógica a la que pudo consultarse. En un corte, el replay toma la última versión publicada de cada clave. El huso de jornada es `America/La_Paz`.

| Campo o transición | Fuente responsable y regla |
| --- | --- |
| `applied_doses` | Operación agrega la confirmación canónica del piloto sanitario. La [consulta candidata](../sql/aplicaciones_confirmadas_sede.sql) excluye registros de la vía anterior y devuelve evidencia parcial. |
| Cero y cierre | Operación establece apertura, cierre y completitud de la jornada. Un cero en jornada completa permanece como dato. La ausencia lleva cantidad nula y estado `missing`. |
| Solicitudes, citas, llegadas y capacidad | Cada área verifica el significado, unicidad y corte de sus eventos. Citas y llegadas son conteos distintos. Se registra capacidad restante en el escenario logístico tras descontar compromisos cuando corresponda. |
| Inventario operativo | Logística suministra dosis utilizables, comprometidas, recepciones confirmadas, límites y expiraciones verificadas. Se respeta producto/presentación o se documenta la conversión a dosis. |
| Revisión de una fila | La nueva versión corrige o retira el valor previo con un sello de disponibilidad posterior. La bitácora nominal y los movimientos pertenecen a Operación. |

El exportador se ejecuta con identidad de servidor autorizada y devuelve únicamente agregados. El CSV de `ml.pilot` representa la misma fila tipada, con vacíos para nulos. El backend normaliza tipos al crear la proyección JSON. Las claves de servicio, identificadores de pacientes y texto clínico quedan fuera del intercambio. [Detalle de la unión sanitaria](../experiments/integracion-y-aprobacion.md)

## El motor selecciona y la autoridad aprueba

La política se guarda con versión y SHA-256 antes del siguiente bloque de evaluación. `ml.selection` devuelve una recomendación de revisión usando ventanas maduras y pares comparables. El host agrupa las ventanas por sede, serie, indicador y horizonte. La aprobación y la revocación se efectúan por una identidad verificada y acotada a la sede. `ml.model_registry` conserva artefacto, política, criterios, evaluación y auditoría en SQLite. Un cambio de huella, política o criterio requiere otra versión.

El registro se inicializa explícitamente con una ruta privada. Cada operación usa una conexión y las decisiones se ejecutan con transacciones de escritura serializadas. Los registros de versiones, evaluaciones, aprobaciones y revocaciones son de solo inserción. El backend debe efectuar copia y restauración consistente del archivo. Si se habilitan varias instancias de servidor, la autoridad de publicación debe quedar en un almacenamiento transaccional común. La implementación actual valida un host único con reinicio del proceso. La autenticación y el repositorio Supabase de producción requieren integración autorizada.

La elección de servidor usa el candidato recomendado si cuenta con aprobación vigente. En su ausencia puede consultar la referencia de respaldo con aprobación propia. Ante evidencia insuficiente, deterioro de la referencia o ausencia de ambas aprobaciones, se muestra indisponibilidad. La recomendación no escribe en el registro.

## Web consulta el pronóstico aprobado

`GET /api/v1/predictions?site_id=<id>&series_id=<id>&target_date=YYYY-MM-DD&horizon=1`

El horizonte es obligatorio en v1. Identifica el resultado aunque dos orígenes compartan la misma fecha objetivo. El arranque del backend vincula el proveedor de identidad, la consulta del candidato exacto y el registro independiente con `create_app(identity, find_forecast, find_approval=registry.find_approval)`. El servidor comprueba sesión, `forecast:read` y sede antes de consultar candidatos. La validación coincide en sede, serie, fecha, horizonte, indicador, versión, fuente y huella del artefacto. La vigencia efectiva es la intersección de la vigencia del pronóstico y su aprobación. La respuesta usa `Cache-Control: private, no-store`.

El [esquema de respuesta](forecast-v1.schema.json) fija los campos y estados del [contrato HTTP](../contrato-v1.md). La versión actual publica un valor puntual. `quality` lleva huellas de evidencia y política. Para exponer intervalos se necesita validación y aprobación específicas, con una ampliación acordada del contrato. [Fixture compartida entre Python y Flutter](../../../app/test/fixtures/forecast_v1_available.json)

Flutter valida el alcance, el horizonte, el indicador, la unidad, las fechas, las huellas y el estado. La pantalla conectada aún utiliza el estado de indisponibilidad hasta que se habilite el transporte autenticado. El piloto sintético conserva su propio tipo de datos y su rótulo. Los resultados experimentales nacional y municipal permanecen en sus reportes.

## Planificación entrega un escenario para revisión

El estudio recibe horizonte, demanda por escenario en dosis adicionales, capacidad restante por periodo, lotes utilizables con fecha de entrada y expiración, máximo autorizado de recepción y, si existen, costos verificables con fuente, moneda y unidades por dosis. Los escenarios se identifican como `synthetic` o como evaluaciones operativas con su fuente y aprobación.

El estudio devuelve plan nominal y robusto, dosis de recepción, peor brecha, uso, expiración, remanente y costo solo si se informó una tarifa válida. La simulación de servicio requiere horas de llegada, duración y puestos cuando se pretende validar una jornada real. El estudio genera evidencia para revisión humana. La confirmación de una compra, traslado o ajuste de stock corresponde a Operación y se registra mediante sus servicios existentes.
