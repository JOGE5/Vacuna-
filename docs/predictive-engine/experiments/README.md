# Fase exploratoria de VacunaPlus

[Protocolo y registro de correcciones](protocolo.md) · [Control de publicación e integración sanitaria](integracion-y-aprobacion.md)

## Bolivia nacional, dosis COVID-19

El [informe nacional](national/metrics.json) usa el mismo test ya observado, 118 fechas desde el 12/06/2022. Es diagnóstico retrospectivo. Cada columna reporta MAE en dosis, con la misma muestra dentro del horizonte.

| Modelo | 1 día | 7 días | 14 días |
| --- | ---: | ---: | ---: |
| Ingenuo semanal | 2.297,15 | 2.297,15 | 2.960,56 |
| Perfil estacional actualizado | 1.894,98 | 2.314,47 | 2.877,51 |
| RF con objetivo bruto | 2.964,55 | 3.249,72 | 3.301,04 |
| RF con objetivo normalizado | 2.690,49 | 4.503,32 | 3.602,11 |
| RF con ventana móvil | 5.385,74 | 5.618,65 | 3.068,88 |
| RF ponderado por recencia | 8.240,12 | 4.351,44 | 2.819,44 |
| RF híbrido estacional | 2.632,38 | 4.261,24 | 3.612,39 |
| ETS aditivo | 1.916,38 | 2.275,67 | 2.902,53 |
| Holt-Winters amortiguado | 1.916,42 | 2.275,71 | 2.902,63 |
| Candidato seleccionado antes del test | Perfil | Perfil | Ingenuo |

Los árboles estiman cada hoja con promedios de los objetivos vistos. Los regímenes con volúmenes altos todavía influyen después de una caída si los rezagos y el calendario llevan al nuevo día a hojas entrenadas con esos niveles. En el test nacional el bosque bruto sobrepredijo en promedio 1.736,22 dosis a un día. La normalización bajó ese sesgo a 1.234,82. La corrección híbrida redujo el MAE a 2.632,38, aunque el sesgo siguió en +1.794,06. El ETS quedó cerca del perfil estacional a un día, con 21,40 dosis de diferencia de MAE. El RF ponderado mejoró a 14 días en el test, pero su MAE de selección no justificó escogerlo. Las cifras distinguen ajuste al cambio de nivel, sesgo y selección anterior al test.

## Ampliación municipal y establecimiento

Se descargaron Parquet y diccionario de tres productos de [Datos Bolivia](https://datosbolivia.github.io/datasets/snis) fijados en el commit `2aebc06529355eb94564acda98c117f53a3231ad`. Los diccionarios atribuyen el origen al SNIS del Ministerio de Salud y Deportes, formularios 301/301a. El esquema observado incluye código municipal, mes, dosis, edad, sexo, lugar y cantidad. El [instructivo 301a de SEDES La Paz](https://www.sedeslapaz.gob.bo/wp-content/uploads/2024/10/301a-instructivo-de-servicios.pdf) describe reporte por establecimiento. Eso no acredita un extracto histórico público con establecimientos. El [RNVe](https://www.minsalud.gob.bo/4761-ministerio-de-salud-dota-600-equipos-informaticos-para-el-registro-nominal-de-vacunacion) es nominal. Un padrón de establecimientos ayuda a identificar sedes, y la serie diaria autorizada requiere otro canal de suministro. No se obtuvo un extracto por establecimiento con permiso de uso.

| Producto y población fija | Periodo analizado | Meses publicados La Paz / El Alto | Meses con menos de cuatro componentes positivos La Paz / El Alto |
| --- | --- | ---: | ---: |
| Segunda dosis de rotavirus, menores de un año | 2015–2025 | 132 / 132 | 7 / 0 |
| Primera dosis SRP, grupo de un año | 2018–2025 | 96 / 96 | 1 / 0 |
| Tercera dosis antineumocócica, menores de un año | 2015–2025 | 132 / 132 | 10 / 0 |

La [auditoría](municipal/source_audit.json) incluye huellas de archivo y esquema, cobertura de calendario y definición de cada serie. Los meses pueden tener componentes ausentes aunque exista el total calculado. El diccionario no explicita una licencia de redistribución, y la [Ley de Estadísticas Oficiales, artículo 23](https://gacetaoficialdebolivia.gob.bo/normas/verGratis_gob/168617) distingue acceso de cesión de derechos. Esta rama conserva auditoría y métricas derivadas. Los CSV mensuales normalizados y las predicciones por fecha se reproducen localmente desde los insumos.

Validación municipal 2024–2025, 24 fechas por fila y horizonte. Se comparan la referencia y la elección congelada en selección.

| Serie | MAE estacional | Selección a 1 mes y MAE | Selección a 3 meses y MAE |
| --- | ---: | --- | --- |
| Rotavirus La Paz | 83,92 | RF ponderado · 90,62 | RF ponderado · 115,16 |
| Rotavirus El Alto | 92,83 | ETS · 62,60 | Perfil estacional · 86,49 |
| SRP La Paz | 87,50 | RF ponderado · 109,92 | RF ponderado · 110,50 |
| SRP El Alto | 179,33 | RF híbrido · 196,32 | Perfil estacional · 213,65 |
| Antineumocócica La Paz | 74,83 | RF ponderado · 83,39 | Perfil estacional · 60,57 |
| Antineumocócica El Alto | 86,67 | RF bruto · 116,36 | RF bruto · 160,23 |

[Rotavirus La Paz](municipal/rotavirus_020101/metrics.json) · [Rotavirus El Alto](municipal/rotavirus_020105/metrics.json) · [SRP La Paz](municipal/srp_020101/metrics.json) · [SRP El Alto](municipal/srp_020105/metrics.json) · [Antineumocócica La Paz](municipal/neumococo_020101/metrics.json) · [Antineumocócica El Alto](municipal/neumococo_020105/metrics.json)

Rotavirus y SRP son reevaluaciones tras el arreglo de implementación. En la parte antineumocócica, reservada tras ese arreglo, el RF normalizado de La Paz a un mes redujo el MAE a 51,69 desde los 87,48 del RF bruto. En El Alto, ETS llegó a 49,92 frente a 86,67 del ingenuo. Son comparaciones de test entre candidatos fijados previamente. En esos dos casos, la regla de selección anterior al test eligió otro modelo. La selección solo mejoró la referencia en uno de los cuatro casos antineumocócicos. Hacen falta otro periodo y mejor trazabilidad temporal para generalizar.

## Intervalos, cambios y planificación

El 80 % nominal se estimó con residuos de una ventana independiente. En antineumocócica la cobertura del test fue entre 75 % y 83,3 %, con 24 meses por caso. En las demás series municipales varió entre 54,2 % y 100 %. En el diagnóstico nacional varió entre 87,3 % y 95,8 % y las bandas resultaron anchas. El modelo se reajusta al empezar el test, de modo que los residuos provienen de un ajuste anterior. La dependencia temporal, las revisiones y el cambio de régimen suman incertidumbre a la cobertura nominal. Los métodos secuenciales que actualizan residuos son una línea posterior, condicionada a disponer de sellos de disponibilidad reales. [Referencia sobre inferencia conformal temporal](https://proceedings.mlr.press/v202/xu23r/xu23r.pdf)

El [escenario sintético Norte/BCG](synthetic/metrics.json) evaluó un límite hipotético de 34 dosis por periodo y cinco días de retraso. A un día el intervalo obtuvo 80 % de cobertura histórica y ancho medio de 10,9 dosis. Reservar el extremo superior redujo la brecha total de 141 a 38 dosis y aumentó la reserva no consumida de 191 a 620. La primera alerta CUSUM de subpredicción del horizonte de un día cayó el 15/09, segundo día de la campaña simulada, y solo sería observable tras recibir la etiqueta. Aparecieron alertas fuera de la campaña. Estos casos prueban el comportamiento del cálculo y no cuantifican utilidad operativa real.

Los [tiempos nacionales](national/timing.json), municipal por serie y [sintéticos](synthetic/timing.json) separan ajuste e inferencia por lote. En los ajustes CPU locales a un hilo, las medianas/p95 fueron 210/386 ms para el nacional (105 ajustes) y 92/152 ms para los municipales (420 ajustes). Son mediciones de cómputo local realizadas mientras se ejecutaban otros experimentos. Falta medir la latencia de integración y definir objetivos de servicio.

## Reproducción

Desde la raíz con `ml/requirements.txt`, Python 3.14 y un directorio temporal para los resultados.

```bash
python -m ml.level_experiment datos/afluencia_bolivia_diaria.csv \\
  --test-start 2022-06-12 --kind retrospective --out /tmp/vacunaplus-nacional-fase2
inputs=$(mktemp -d)
snis=https://raw.githubusercontent.com/andres-chirinos/snis/2aebc06529355eb94564acda98c117f53a3231ad
for spec in rotavirus:antirrotavirica_2010_2025 srp:srp_2018_2025 neumococo:antineumococica_2011_2025; do
  label=${spec%%:*}
  folder=${spec#*:}
  curl -fLsS "$snis/datos/servicios/vacunas/$folder/datapackage.json" -o "$inputs/$label.json"
  curl -fLsS "$snis/datos/servicios/vacunas/$folder/datos.parquet" -o "$inputs/$label.parquet"
done
python -m ml.snis_extension "$inputs" --out "$inputs/normalized"
for file in "$inputs/normalized/"*.csv; do
  series=$(basename "$file" .csv)
  kind=retrospective
  if [[ "$series" == neumococo_* ]]; then kind=new_holdout; fi
  python -m ml.level_experiment "$file" --frequency M --test-start 2024-01 \\
    --kind "$kind" --out "$inputs/$series"
done
```

Para el escenario sintético, normalizar la serie ficticia con el mismo corte de disponibilidad y ejecutar el protocolo con retraso conservador.

```bash
python - <<'PY'
from pathlib import Path
import pandas as pd
from ml.pilot import FINAL, load, parse_timestamp, snapshot
source = Path("datos/piloto_vacunaplus_sintetico.csv")
series = load(source)[("sim-sede-norte", "sim-bcg", "vacunaplus-synthetic-v1")]
latest = snapshot(series, parse_timestamp("2026-12-07T00:00:00-04:00"))
pd.DataFrame([
    {"fecha": str(day), "dosis": row.doses, "unit": "doses"}
    for day, row in sorted(latest.items()) if row.quality in FINAL
]).to_csv("/tmp/vacunaplus-sim-norte-bcg.csv", index=False)
PY
python -m ml.level_experiment /tmp/vacunaplus-sim-norte-bcg.csv \\
  --test-start 2026-09-01 --kind synthetic --delay 5 --planning-limit 34 \\
  --out /tmp/vacunaplus-sintetico-fase2
```
