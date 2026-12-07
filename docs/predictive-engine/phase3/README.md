# Selección adaptativa, logística e integración

## Selección congelada

La [política exploratoria](selection-policy.json) se versionó en `8ace1a1` antes del replay. Reutiliza las salidas existentes de nueve candidatos. No ajusta hiperparámetros ni incorpora otro modelo. El demostrador exige tres ventanas maduras, al menos 20 pares por ventana y 80 % de cobertura. El candidato debe mejorar el MAE medio al menos 5 %, ganar al menos dos ventanas y evitar una pérdida mayor al 10 % en cualquiera. Los umbrales son reglas exploratorias de ingeniería. Operación y Coordinación deben fijar los de producción antes del siguiente corte real.

Primero se comprueba la referencia. Luego se filtran candidatos por cobertura pareada y el MAE se compara en una muestra común para todos los elegibles. Si la intersección pierde cobertura, se conserva una referencia que pasó la comprobación inicial. Los empates siguen el orden de parsimonia de la política. Se omiten ventanas cuyo cierre aún no está disponible. Una señal de deterioro de un candidato excluye esa versión y la de la referencia exige revisión. La ventana se desplaza al cerrar datos nuevos. Los reportes de selección carecen de permisos de publicación. En el test nacional ya conocido, el perfil propuesto a siete días obtuvo MAE de 2.314,47 frente a 2.297,15 de la referencia. El replay deja ese resultado como diagnóstico y conserva la política para la siguiente evaluación.

| Serie de replay | 1 día | 7 días | 14 días |
| --- | --- | --- | --- |
| Nacional, retrospectiva | Perfil estacional | Perfil estacional | Ingenuo semanal |
| Norte/BCG, sintética | ETS | Holt-Winters amortiguado | ETS |

Los [reportes](selection/) contienen huella de política, corte asumido, fechas de ventanas, tamaño común y motivo por candidato. El CSV nacional es una evaluación ya conocida y el período sintético usa cinco días de retraso supuesto. La política exploratoria diaria no se trasladó a las ventanas mensuales, que requieren criterios propios de muestra. La simulación de estrategias queda separada de las aprobaciones. En operación, la selección o el respaldo se materializan únicamente si la versión exacta tiene aprobación vigente para el resultado consultado.

## Evaluación logística

Se compararon dos asignaciones con los mismos tres escenarios de una semana ficticia. La demanda adicional es solicitud menos cita confirmada y la capacidad restante toma los valores del escenario regular. El inventario inicial es saldo utilizable menos compromiso en la primera jornada regular. El techo de recepción de 30 dosis reutiliza la diferencia de stock del [escenario de planificación existente](../scenarios.json). Las fechas relativas de vencimiento de lotes se fijaron para el ejercicio de software y no son datos de vida útil de vacunas. [Resultados reproducibles](logistics/study.json)

| Enfoque | Recepción en dosis | Peor brecha en dosis | Dosis expiradas en semana regular |
| --- | ---: | ---: | ---: |
| LP nominal, optimizado para semana regular | 17 | 11 | 73 |
| LP robusto, minimiza el peor escenario | 28 | 0 | 84 |

Se aplican límites de llegada, expiración y capacidad. La recepción común se decide antes de conocer el escenario. El LP admite recourse por escenario y conoce su trayectoria al calcular la cota. Se redondea primero el ruido numérico alrededor de enteros y se truncan fracciones reales, y después se vuelve a evaluar por día con inventario y FEFO. La comparación se refiere a esos planes ejecutables del ejercicio. Entre soluciones de igual objetivo se priorizan menor pérdida agregada, expiración y menor recepción en ese orden. La robustez se limita al conjunto de escenarios estudiado. [SciPy HiGHS](https://docs.scipy.org/doc/scipy/reference/generated/scipy.optimize.linprog.html) · [Costo de la robustez](https://pubsonline.informs.org/doi/10.1287/opre.1030.0065)

El estimador usa cantidad faltante como objetivo cuando la moneda y los costos están ausentes. Si Operación suministra costo por dosis faltante, expirada y adicional, el objetivo puede ordenar los planes por costo nominal o por el mayor costo entre escenarios. En la semana exigente, el plan robusto evita 11 faltantes con 11 dosis adicionales y el mismo vencimiento. El costo de esa decisión depende de las tarifas autorizadas. El estudio conserva `currency: null` y resultados en dosis.

La simulación de eventos discretos mantuvo cinco llegadas y los mismos puestos, duración y stock. A la apertura sirvió a las cinco con espera media de dos turnos abstractos. Con llegadas espaciadas sirvió a las cinco con espera cero. Con todas en el último turno sirvió a una de cinco. Sirve para estudiar patrones de llegada y capacidad dentro de una jornada. Las horas, tiempos de servicio, deserción y recursos reales se validan con Telemetría de Operación. [Orden temporal de eventos](https://simpy.readthedocs.io/en/latest/topical_guides/time_and_scheduling.html)

## Entregas comprobables y dependencias de operación

| Cerrado en la rama | Dependencia para uso real |
| --- | --- |
| Política versionada, replay, reglas de cobertura, desempate, revisión y respaldo | Agregados maduros para la sede, intervalo y vacuna reales. Acordar umbrales de promoción y deterioro antes del siguiente corte. |
| Comparación nominal y robusta con vencimiento, capacidad, brecha y simulación de cola | Escenarios de demanda calibrados, precios y penalizaciones autorizados, inventario, recepción, vencimiento y tiempos operativos reales por establecimiento. |
| Registro persistente de versión, evidencia, aprobación y revocación y endpoint privado probado al reabrir la base | Roles y escritura habilitados por el backend autenticado, copia segura y decisión del responsable por sede. |
| Contratos de intercambio, decodificador y fixture Python–Flutter | Aprobación del contrato por Operación y Plataforma Web. Implementar transporte autenticado y publicación canónica del agregado en SAL-07. |

[Contratos v1 y ejemplo compartido](../contracts/README.md)

## Reproducir la evidencia

Desde la raíz del repositorio con el entorno fijado en `ml/requirements.txt`.

```bash
python -m ml.logistics_study datos/piloto_vacunaplus_sintetico.csv --reference docs/predictive-engine/scenarios.json
for scope in national synthetic; do
  asof=2022-06-11; lag=0
  if [[ "$scope" == synthetic ]]; then asof=2026-08-31; lag=5; fi
  for h in 1 7 14; do
    python -m ml.selection "docs/predictive-engine/experiments/$scope/h$h.csv" \\
      --metrics "docs/predictive-engine/experiments/$scope/metrics.json" --horizon "$h" \\
      --policy docs/predictive-engine/phase3/selection-policy.json --as-of "$asof" --lag "$lag"
  done
done
python -m unittest discover -s ml/tests -v
```
