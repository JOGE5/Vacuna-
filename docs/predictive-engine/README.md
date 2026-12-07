# Motor predictivo y planificación de VacunaPlus

Rama `feature/predictive-engine`, árbol de trabajo independiente, base `d1d549e5fe78f615daf7bcde126cfbc9919101e9` de `origin/main`. La evidencia de esta revisión cubre dosis registradas de COVID a nivel nacional y dosis del PAI por municipio. La planificación por sede requiere el piloto agregado descrito en el [contrato propuesto](contrato-v1.md). El [piloto sintético, replay por fecha de disponibilidad y preflight de PostgreSQL](validacion-sede.md) permiten probar ese flujo.

La [fase exploratoria de cambio de nivel](experiments/README.md) amplía las fuentes bolivianas y registra las comparaciones ETS/RF, los intervalos y el control explícito de aprobación.

La [fase de selección adaptativa e integración](phase3/README.md) incorpora la política congelada, el estudio logístico y el registro persistente.

## Reproducir

Desde la raíz del repositorio, con Python 3.14, en CPU. Se usaron Python 3.14.10, scikit-learn 1.8.0, pandas 3.0.0 y semilla 42. La instalación fija todas las dependencias y el cálculo de modelos utiliza un hilo.

```bash
python3.14 -m venv ml/.venv
source ml/.venv/bin/activate
python -m pip install -r ml/requirements.txt
python -m pip check
python -m unittest discover -s ml/tests -v
out=$(mktemp -d)
python -m ml.benchmark datos/afluencia_bolivia_diaria.csv --delay 0 2 --out "$out/national"
python -m ml.profile datos/afluencia_bolivia_diaria.csv
python -m ml.planning docs/predictive-engine/scenarios.json
```

Para los cuatro experimentos municipales, realizar la descarga y normalización de [fuentes fijadas por commit](fuentes.md). Después ejecutar, con la misma variable `inputs`.

```bash
for series in bcg_020101 bcg_020105 pentavalente_020101 pentavalente_020105; do
  python -m ml.benchmark "$inputs/normalized/$series.csv" --frequency M \
    --test-start 2024-01 --delay 0 1 --out "$out/$series"
done
```

El kit original se ejecutó desde su propia carpeta con `python -m unittest -v` (5/5) y `python benchmark.py /ruta/datos/afluencia_bolivia_diaria.csv --out /ruta/temporal`. Su [resultado original reproducido](results/national/kit_metrics.json) conserva la partición y la definición de rezagos del kit. El benchmark extendido mantiene el mismo test nacional y usa ventanas de validación más recientes de idéntico tamaño para cada horizonte.

## Diseño experimental

- Serie diaria reindexada antes de calcular rezagos. Las fechas ausentes conservan `NaN`. Cualquier valor nulo reportado en una fila, duplicado, negativo, no entero o de unidad distinta cuando se declara se rechaza.
- Tres ventanas expansivas de validación de 42 días para el caso diario y 12 meses para el mensual. Se ajustan modelos e imputadores con las etiquetas disponibles al primer origen de cada ventana. La selección usa el MAE medio de validación. Para cada objetivo a horizonte `h`, el origen es `t − h` y las variables alcanzan como máximo `t − h − retraso`. La última validación termina antes de la primera fecha objetivo de test y sus etiquetas ya están disponibles al primer origen de test bajo el supuesto de retraso.
- Los horizontes 7/14 días y 3 meses son directos. Se predice el objetivo a esa distancia desde cada origen, usando un modelo específico por horizonte. No se evalúa la suma de dosis de una semana ni de un trimestre. El ingenuo estacional toma la última ocurrencia de la misma posición de calendario que el origen puede observar.
- La comparación usa la intersección de fechas con etiqueta publicada y referencias disponibles. Cada CSV conserva filas fuera de la muestra común. `last_observed` toma el último valor conocido y permite saltar un hueco. Se comparan también media móvil, mediana estacional, perfil estacional ajustado al nivel reciente, Random Forest calendario y con rezagos (profundidades 6/12), y boosting con pérdida absoluta. Las permutaciones solo se ejecutan en validación, con cinco repeticiones por característica.
- WAPE es suma de errores absolutos dividida por suma de dosis. El sesgo lleva signo predicción menos observado. El JSON identifica muestra, cobertura, periodos, corte, parámetros de versión y mejora respecto al ingenuo estacional. No se publican intervalos sin calibración temporal independiente.

## Resultados

### Serie nacional de dosis administradas contra COVID-19

Test a partir del 12/06/2022, 118 fechas observadas comparables por fila. El experimento del kit seleccionó RF con rezagos y profundidad 12, MAE **4.890,03**, frente a **2.297,15** del ingenuo semanal. El benchmark ampliado reproduce la referencia y compara las alternativas en el mismo test.

| Horizonte, retraso supuesto | Elección previa al test | MAE elección | MAE ingenuo estacional | MAE mejor RF según validación |
| --- | --- | ---: | ---: | ---: |
| 1 día, 0 | Perfil estacional actualizado | **1.894,98** | 2.297,15 | 3.974,43 |
| 7 días, 0 | Perfil estacional actualizado | 2.314,47 | **2.297,15** | 3.655,23 |
| 14 días, 0 | Ingenuo estacional | **2.960,56** | 2.960,56 | 4.667,93 |
| 1 día, 2 | Perfil estacional actualizado | **2.183,73** | 2.297,15 | 4.030,28 |
| 7 días, 2 | Perfil estacional actualizado | **2.733,29** | 2.960,56 | 20.765,44 |
| 14 días, 2 | Perfil estacional actualizado | **2.880,37** | 3.015,70 | 6.737,84 |

A un día sin retraso, el perfil redujo el MAE en **17,5 %**, el RMSE de 3.346,12 a 2.662,67 y el WAPE de 30,7 % a 25,3 %. El beneficio cayó a 4,9 % con dos días de retraso. La alternativa calcula el patrón por día semanal relativo al volumen de su semana y lo ajusta con el nivel reciente observado. A siete días, el modelo seleccionado en validación perdió por 17,32 dosis ante el ingenuo estacional. A 14, la mediana estacional obtuvo 2.813,78 dosis, el menor MAE observado en este test, pero la selección previa fue el ingenuo. Hace falta un periodo nuevo para evaluar una regla que cambie la selección.

La mediana pasó de 22.406 dosis en la primera ventana de validación a 6.743,5 en el test. El mejor RF a un día sobrepredijo en promedio 2.733,14 dosis, con un MAE de 5.020,4 en laborables y 1.280,3 en fin de semana. El bosque de calendario superó 25.800 dosis de MAE en laborables. Al permutar variables del RF con rezagos en validación, el día de la semana aumentó el MAE medio en unas 1.483 dosis y el primer valor disponible en 368. Estos resultados son compatibles con cambios de nivel y patrón semanal. La permutación de variables correlacionadas mide sensibilidad del modelo, no una causa de vacunación.

Evidencia de [métricas y permutación](results/national/metrics.json), [predicciones y cortes a un día](results/national/h1_delay0.csv), [gráfico a un día](results/national/h1_delay0.svg), [a siete días](results/national/h7_delay0.svg) y [a catorce días](results/national/h14_delay0.svg). El resultado de dos días de retraso es un supuesto sobre disponibilidad, porque OWID no da un historial de lo que se conocía en cada fecha.

### PAI municipal de La Paz y El Alto

132 meses publicados por serie, 2015–2025. Test 2024–2025 con 24 meses comunes por experimento. Tabla en dosis, sin retraso supuesto. Las cifras del RF que aquí aparecen como selección eran las mejores de validación en esos casos y se mantuvieron en test.

| Serie | MAE 1 mes de elección previa | Estacional 1 mes | MAE 3 meses de elección previa | Estacional 3 meses |
| --- | ---: | ---: | ---: | ---: |
| BCG La Paz | 95,58 · último observado | 125,58 | 79,38 · último observado | 125,58 |
| BCG El Alto | 56,71 · último observado | 91,50 | 152,43 · RF | 91,50 |
| Pentavalente 3 La Paz | 83,72 · RF | 70,88 | 57,26 · media móvil | 70,88 |
| Pentavalente 3 El Alto | 119,81 · RF | 88,12 | 131,25 · boosting | 88,12 |

En los 16 casos municipales (cuatro series, dos horizontes y dos supuestos de disponibilidad), el menor MAE de test siempre correspondió a un método simple. Con un mes de retraso, por ejemplo, el último observado para BCG de La Paz a un mes dio 65,58 frente a 125,58 del estacional, mientras que el RF seleccionado para BCG de El Alto dio 118,73 frente a 91,50. La caída interanual de aplicación y la sobrepredicción de varios modelos en 2024–2025 son coherentes con un cambio de nivel. La disponibilidad real, las causas de esa caída y la calidad de los cierres administrativos requieren datos adicionales.

[Auditoría y contraste 301a](results/municipal/snis_audit.json) · [BCG La Paz](results/municipal/bcg_020101/metrics.json) · [BCG El Alto](results/municipal/bcg_020105/metrics.json) · [Pentavalente La Paz](results/municipal/pentavalente_020101/metrics.json) · [Pentavalente El Alto](results/municipal/pentavalente_020105/metrics.json).

## Verificación y estado

| Requisito | Evidencia y estado |
| --- | --- |
| ML-01 a ML-04 / CP-ML01 a 04, 06 a 08 | Kit ejecutado, datos verificados contra el archivo original, benchmark nacional repetible. Pruebas de huecos de calendario, cero real, errores de entrada, fechas comunes, selección anterior al test y datos insuficientes. |
| ML-05 y ML-06 / CP-ML05 y 12 | Cotejo municipal ejecutado, pruebas de grano y componentes. Pruebas cambian o enmascaran observaciones posteriores al origen para verificar características, ajustes y pronósticos. |
| ML-07 / CP-ML09 y 10 | CLI de simulación con demanda, stock y capacidad en dosis, reposición y sensibilidad. [Resultados hipotéticos](results/scenarios.json) y pruebas de insumos ausentes, unidades y cero. |
| ML-08 / CP-ML11 a 13 | Adaptador WSGI comprobado en proceso con identidad, repositorio y reloj inyectados. Se probaron acceso ajeno, datos faltantes, vencimiento y error. La autenticación real, manejo de versión en Flutter y prueba integrada con Supabase están pendientes del acuerdo entre áreas. |
| ML-09 / CP-ML14 | Importancia por permutación, análisis de errores y rezagos, gráficos SVG de test. [Medición CPU](results/national/timing.json) en Intel Core i5-12450HX/Linux, RF h=1, 471 filas y una predicción por llamada. La latencia de red y almacenamiento está pendiente del backend de integración. |
| MIN-08 | CI configurada y comandos equivalentes ejecutados localmente. La rama remota `integration/testing` no apareció en la verificación y la revisión compartida del contrato sigue abierta. |

No hay piloto diario por sede ni instantáneas históricas con fecha de disponibilidad real. Las dosis aplicadas miden actividad observada y pueden estar limitadas por capacidad y stock. Mantener el modelo en evaluación hasta disponer de datos locales, confirmar umbrales de calidad/cobertura, validar con otro periodo e instrumentar seguimiento de error, sesgo, faltantes y deriva por sede y producto. El repositorio de artefactos del adaptador debe publicar solo versiones aprobadas con vencimiento, y el reentrenamiento debe quedar sujeto a revisión. La rama publicada contiene métricas municipales calculadas y el procedimiento para regenerar las series. La revisión local conserva las tablas y gráficos por fecha.
