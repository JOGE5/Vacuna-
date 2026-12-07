# Validación técnica de históricos por sede

El piloto evalúa **dosis aplicadas diarias** por sede, producto y fuente. Para cada origen toma el último estado de cada fecha disponible al cierre del día en `America/La_Paz`. Una revisión posterior queda fuera de las características de ese pronóstico. El corte final solo fija las etiquetas contra las que se mide el error. Se comparan a 1, 7 y 14 días el ingenuo estacional, el último observado, la media móvil, la mediana estacional y el perfil actualizado en fechas comunes. El reporte muestra cobertura y puede devolver `insufficient_data`. Este replay sirve para contrastar referencias antes de seleccionar un modelo para una sede.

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
