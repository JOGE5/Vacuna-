# Validación técnica de históricos por sede

El piloto evalúa **dosis aplicadas diarias** por sede, producto y fuente. Para cada origen toma el último estado de cada fecha disponible al cierre del día en `America/La_Paz`. Una revisión posterior queda fuera de las características de ese pronóstico. El corte final solo fija las etiquetas contra las que se mide el error. Se comparan a 1, 7 y 14 días el ingenuo estacional, el último observado, la media móvil, la mediana estacional y el perfil actualizado en fechas comunes. El reporte muestra cobertura y puede devolver `insufficient_data`. Este replay sirve para contrastar referencias antes de seleccionar un modelo para una sede.

## Histórico sintético de VacunaPlus

El [CSV del piloto](../../datos/piloto_vacunaplus_sintetico.csv) contiene 1.614 filas versionadas para 1.460 combinaciones de fecha, sede y vacuna entre el 01/12/2025 y el 30/11/2026. Las sedes Norte y Sur y los identificadores de BCG y pentavalente llevan prefijo `sim-`. La fuente `vacunaplus-synthetic-v1` identifica todas las filas. Las fechas, cantidades, campañas, cierres, retrasos y eventos de stock son supuestos de simulación para pruebas.

- 1.270 reportes completos iniciales, 154 parciales con su revisión posterior y 36 reportes ausentes. Entre los 1.424 días con dato definitivo hay 313 cierres confirmados y 32 días abiertos con personas atendidas y stock utilizable cero.
- Las solicitudes se simulan con una dosis prevista por solicitud única. Las citas se limitan por capacidad y las llegadas con cita por citas confirmadas. Las dosis aplicadas se limitan por atención, capacidad y stock utilizable al inicio de la jornada. La reposición semanal simulada y el consumo generan variaciones de stock. El CSV expresa cantidades en dosis o personas, según el nombre de la columna.
- El test empieza el 01/09/2026 y usa el corte de disponibilidad del 07/12/2026 a las 00:00 de Bolivia. Entre las cuatro series hay 356 observaciones definitivas de test. La muestra común contiene **348 a 1 día**, **223 a 7 días** y **223 a 14 días**. La referencia estacional exacta a 7 y 14 días puede depender de un reporte del propio día de origen que aún no llegó. El [reporte JSON](results/pilot/metrics.json) muestra los MAE y la cobertura por serie, horizonte y referencia. Estas métricas miden desempeño sobre el escenario generado.

Desde la raíz del repositorio, con el entorno del motor activo.

```bash
python -m ml.synthetic_pilot --out /tmp/vacunaplus-piloto.csv
cmp /tmp/vacunaplus-piloto.csv datos/piloto_vacunaplus_sintetico.csv
python -m ml.pilot /tmp/vacunaplus-piloto.csv --test-start 2026-09-01 \
  --audit-cutoff 2026-12-07T00:00:00-04:00 --kind synthetic
```

## Demo en Flutter

En el modo `VACUNAPLUS_DEMO=true`, abre **Más → Análisis predictivo** con un perfil de Administración o Coordinación. Los filtros cubren sede, vacuna y horizonte. Selecciona un día del gráfico o avanza con las flechas para ver el valor observado, el pronóstico y el corte real del replay. Los trazos interrumpidos conservan los faltantes. Los importes del simulador forman un escenario explícito de dosis adicionales. Pasa de 110 a 140 dosis de stock utilizable para ver cómo cambia la brecha manteniendo la capacidad.

```bash
python -m ml.export_pilot_replay datos/piloto_vacunaplus_sintetico.csv \
  --out app/lib/core/pilot_replay_data.g.dart
cd app
flutter run -d chrome --dart-define=VACUNAPLUS_DEMO=true
```

Flutter lee un artefacto generado con la huella del CSV, predicciones históricas de la referencia semanal exacta y observaciones disponibles al corte de auditoría. En modo conectado el panel indica falta de un pronóstico aprobado por sede.

## Preflight del origen

El esquema inicial contiene `vacunaciones.fecha` y `vacunaciones.creado_en`. Permite contar aplicaciones por sede y vacuna y estimar qué filas se crearon después de un corte. Los registros faltantes pueden ser días con cero aplicaciones, jornadas cerradas o falta de reporte. La fecha de creación del evento tampoco identifica por sí sola cuándo se publicó un agregado revisable. Se necesita que operación produzca el cierre y registre su primera disponibilidad y las versiones posteriores.

La consulta [cobertura_sede.sql](sql/cobertura_sede.sql) es de solo lectura y solo devuelve conteos por sede y vacuna. La prueba descartable [validar_cobertura_local.sh](sql/validar_cobertura_local.sh) aplica la migración existente a un PostgreSQL temporal con dos sedes sintéticas y comprueba que las filas tardías no se cuentan como visibles. Se ejecutó en PostgreSQL **18.7**, con dos aplicaciones visibles y una tardía en la primera sede y una tardía en la segunda. La prueba usa roles ficticios en una base local y se detiene al terminar.

```bash
bash docs/predictive-engine/sql/validar_cobertura_local.sh
```

## Aplicar al histórico anonimizado

Cabecera mínima en CSV UTF-8, con una fila por versión de cada día. Los IDs corresponden a sede y vacuna, y `source` identifica el origen del agregado.

```csv
local_date,site_id,vaccine_id,source,version,available_at,quality_status,is_open,applied_doses
```

- `local_date` en formato `YYYY-MM-DD` y `available_at` con zona explícita. Para cada fecha, las versiones son enteros positivos con marcas de disponibilidad estrictamente crecientes.
- Una jornada completa abierta puede tener cero dosis. Una jornada cerrada con reporte completo tiene cero dosis. Una jornada faltante deja la cantidad vacía. Una revisión vigente reemplaza la versión anterior aunque retire la observación.
- Usar `complete` o `revised` para observaciones definitivas, y `partial` o `missing` cuando la cobertura es incierta. El validador rechaza cabeceras ajenas al contrato, incluidos campos de pacientes.
- Fijar el inicio del test antes de leer sus resultados. Usar un corte de auditoría que permita observar la publicación final de los días evaluados. El CSV real y las salidas con IDs de sede se guardan fuera del repositorio público.

```bash
python -m ml.pilot /ruta/agregados.csv --test-start 2026-10-01 \
  --audit-cutoff 2026-12-07T00:00:00-04:00 --kind pilot
```

El CLI procesó dos series sintéticas de 84 días cada una y evaluó 24 de 25 observaciones de prueba por sede y horizonte. Las pruebas incluyeron cierres, un cero en jornada abierta, ausencia, una corrección tardía y un caso de muestra insuficiente. En Drive se localizaron contratos y kits de los equipos. El [formulario SNIS de consolidación](https://snis.minsalud.gob.bo/32-instrumentos/consolidacion) es periódico, y el [RNVe](https://www.minsalud.gob.bo/4761-ministerio-de-salud-dota-600-equipos-informaticos-para-el-registro-nominal-de-vacunacion) se describe como un registro nominal. La validación empírica por sede requiere una extracción diaria anonimizada y versionada autorizada por operación.
