# Fuentes y granularidad

Inspección del 7 de diciembre de 2026. El original de VacunaPlus se conserva por hash. El material externo se descargó a un directorio temporal para contrastar las fuentes y reproducir los experimentos.

| Fuente | Unidad y alcance comprobados | Forma de uso |
| --- | --- | --- |
| [Our World in Data, vacunación COVID-19](https://github.com/owid/covid-19-data/tree/dc00e7296b17ab5548092c9e388b6fac6751f095/public/data/vaccinations) | Dosis por día de observación, código nacional BOL. Coinciden 589/589 valores con `daily_vaccinations_raw` y 1/589 con la serie suavizada. El intervalo 2021-02-03 a 2022-10-07 tiene 612 días, 23 ausencias, cero duplicados y cero valores negativos. | Referencia de metodología y comparación de modelos. SHA-256 local `61d02e06b37208357f70c2b10f59ac2ffc60b751ec1bb83c48e51bbc85884726`. La lista de ausencias está en [metrics.json](results/national/metrics.json). |
| [Ministerio de Salud vía BoliGráfica](https://github.com/dquintani/vacunacion/) | Los metadatos OWID enlazan a BoliGráfica, cuyo repositorio atribuye al Ministerio y documenta transcripción de la fuente. OWID calcula la diferencia de acumulados de días consecutivos. | El histórico no incorpora sello de disponibilidad de cada dato ni versiones por fecha de consulta. El retraso de dos días en el benchmark es un supuesto de sensibilidad. |
| [SNIS-VE y formulario ministerial 301a](https://snis.minsalud.gob.bo/component/jdownloads/?Itemid=101&catid=2&id=1152&m=0&task=download.send) | El formulario contiene mes, año, municipio y establecimiento. El [tablero 301a](https://estadisticas.minsalud.gob.bo/Reportes/Form_301_2025.aspx) devolvió la página de consulta. | Referencia primaria de definición y estructura. La presencia del campo establecimiento no verifica acceso público, continuidad ni calidad a ese nivel. |
| [Datos Bolivia, catálogo SNIS](https://datosbolivia.github.io/datasets/snis) | [BCG](https://github.com/andres-chirinos/snis/tree/2aebc06529355eb94564acda98c117f53a3231ad/datos/servicios/vacunas/bcg), [pentavalente](https://github.com/andres-chirinos/snis/tree/2aebc06529355eb94564acda98c117f53a3231ad/datos/servicios/vacunas/pentavalente_2015_2025) y [padrón municipal](https://github.com/andres-chirinos/snis/tree/2aebc06529355eb94564acda98c117f53a3231ad/referencias/municipios) inspeccionados en Parquet y diccionario. Las dos vacunas contienen cantidades **municipales mensuales**. | Benchmark en La Paz (`020101`) y El Alto (`020105`), 2015–2025. Edad menor de un año, sexo y lugar sumados dentro del mismo municipio/mes. Pentavalente restringida a la tercera dosis. |
| [Producción sanitaria municipal de mauforonda](https://github.com/mauforonda/minsalud_servicios/tree/46f4adae7f071f5d88e67a6552e45855672d3187) | Espejo del Ministerio, formulario 301a, índice 2005–2024. Se abrió [BCG 2023](https://github.com/mauforonda/minsalud_servicios/blob/46f4adae7f071f5d88e67a6552e45855672d3187/clean/2023/vacunaciones-en-menores-de-1-ano/bcg.csv). | Códigos numéricos `20101`/`20105` contrastados con el padrón de seis dígitos. Los cuatro componentes por sexo/lugar suman el total publicado. Coinciden 12/12 meses por municipio, 14.458 dosis en La Paz y 14.746 en El Alto. Ambos espejos derivan de SNIS. |
| [INE, Registros Administrativos de Salud](https://www.ine.gob.bo/index.php/registros-administrativos-salud/) | Publica el cuadro anual 2005–2025 de dosis en menores de un año por departamento y vacuna. | Contraste de definición y escala territorial. El cuadro anual queda fuera del ajuste y del cotejo numérico municipal. |

BCG añade grupos de 1 a 4 años en 2024–2025. La selección fija `edad_grupo = '<1'` evita ese cambio de población. Algunas celdas por sexo/lugar no aparecen en Datos Bolivia, que conserva cantidades positivas en los archivos inspeccionados. La comparación de 2023 confirma que las celdas ausentes del subconjunto de BCG cotejado en La Paz eran ceros reportados por el otro espejo. Para otros meses o productos la ausencia de una celda es ambigua. Las cuatro series tienen al menos un componente publicado en los 132 meses. Sus etiquetas son sumas publicadas y la completitud del reporte sigue sujeta a revisión. La cobertura se mide sobre observaciones publicadas, no sobre todas las aplicaciones reales.

OWID atribuye su material a CC BY y pide citar a Mathieu, Ritchie, Ortiz-Ospina et al., [*A global database of COVID-19 vaccinations*](https://doi.org/10.1038/s41562-021-01122-8). Los dos repositorios secundarios bolivianos y los diccionarios revisados carecen de una licencia explícita verificada para estos archivos. En la rama se publican las métricas calculadas y el procedimiento de reproducción. Las tablas y gráficos municipales por fecha se conservan como evidencia local. El acceso a estadísticas oficiales no supone una licencia de cesión según el [artículo 23 de la Ley de Estadísticas Oficiales](https://gacetaoficialdebolivia.gob.bo/normas/verGratis_gob/168617).

Huellas, coincidencias, sumas y resultados de normalización disponibles en [auditoría OWID](results/national/owid_audit.json) y [auditoría municipal](results/municipal/snis_audit.json). El [kit del área](https://drive.google.com/file/d/1nocufHviUTqfp7JOqD9rFvPAPCACw_hV/view) tiene SHA-256 `5cc6e63d99c988fe390a97da51490ce05770849d45ff666251897ba0302377e3`.

## Descarga de insumos para reproducir

Desde la raíz del repositorio, con una carpeta temporal nueva.

```bash
inputs=$(mktemp -d)
owid=https://raw.githubusercontent.com/owid/covid-19-data/dc00e7296b17ab5548092c9e388b6fac6751f095/public/data/vaccinations
snis=https://raw.githubusercontent.com/andres-chirinos/snis/2aebc06529355eb94564acda98c117f53a3231ad
servicios=https://raw.githubusercontent.com/mauforonda/minsalud_servicios/46f4adae7f071f5d88e67a6552e45855672d3187
curl -fLsS "$owid/vaccinations.csv" -o "$inputs/owid.csv"
curl -fLsS "$owid/locations.csv" -o "$inputs/owid-locations.csv"
curl -fLsS "$snis/datos/servicios/vacunas/bcg/datos.parquet" -o "$inputs/bcg.parquet"
curl -fLsS "$snis/datos/servicios/vacunas/pentavalente_2015_2025/datos.parquet" -o "$inputs/pentavalente.parquet"
curl -fLsS "$snis/referencias/municipios/datos.parquet" -o "$inputs/municipios.parquet"
curl -fLsS "$servicios/clean/2023/vacunaciones-en-menores-de-1-ano/bcg.csv" -o "$inputs/301-bcg-2023.csv"
python -m ml.owid_audit datos/afluencia_bolivia_diaria.csv "$inputs/owid.csv" "$inputs/owid-locations.csv"
python -m ml.snis "$inputs" --out "$inputs/normalized"
```
