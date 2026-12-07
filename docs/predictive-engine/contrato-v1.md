# Propuesta de contrato v1 para revisión de integración

El borrador toma como base [SAL-07 en la revisión sanitaria `84b22a4`](https://github.com/JOGE5/Vacuna-/blob/84b22a492207d46ef982de7370a6c9c613e54bed/docs/healthcare-operations/entrega-revision.md). El piloto tiene asignaciones de sede y atención presencial persistente. Los cupos, compromisos y el enlace con solicitudes y citas siguen pendientes. La revisión cruzada con ciudadanía, operación y ADM-12 de coordinación conserva la autorización conjunta por rol y sede y la distinción entre dosis, personas y disponibilidad. Para validar la entrega de agregados, usar el [replay por disponibilidad](validacion-sede.md). Las asignaciones y códigos que vea Flutter se resolverán desde un backend autorizado. Los IDs bigint de sedes se representan como cadenas decimales en JSON para conservar precisión también en web.

## Agregado diario de entrada

Una fila por `local_date, site_id, vaccine_id, source, version`. El calendario es `America/La_Paz`. Para inventario, mantener la misma presentación comercial o llevar una conversión trazable a dosis. La vista que entrene un modelo deberá resolver una instantánea por fecha según lo disponible al origen y mantener revisiones.

| Campo | Definición propuesta |
| --- | --- |
| `local_date, site_id, vaccine_id, municipality_snis` | Fecha del evento, IDs del catálogo y código territorial histórico cuando ya exista la correspondencia. Mantener el municipio como cadena de seis dígitos. |
| `requested_doses` | Dosis solicitadas para esa fecha y producto. Si ciudadanía solo aporta solicitudes únicas o personas, conservar `unique_requests` por separado hasta acordar deduplicación y conversión. |
| `confirmed_appointments` | Citas confirmadas para esa fecha al corte de la instantánea. Definir cancelación, reprogramación y no presentación con ciudadanía. |
| `arrivals_with_appointment, arrivals_without_appointment` | Personas que efectivamente llegaron, deduplicadas dentro de cada serie diaria. Categorías mutuamente excluyentes según el estado al llegar. |
| `attended_people, not_vaccinated_people` | Personas atendidas y subconjunto sin aplicación, cuando operación pueda deduplicar y la clasificación esté cerrada. |
| `applied_doses` | Dosis confirmadas con aplicación registrada. Correcciones entran como nueva versión del agregado. |
| `capacity_doses, usable_stock_doses, committed_doses, confirmed_inbound_doses` | Capacidad para el periodo, saldo utilizable antes de descontar compromisos, compromiso vigente y entrada confirmada pendiente. Capturar todos al mismo corte y por el mismo producto/presentación. |
| `is_open, campaign_active, available_at, version, source, quality_status` | Jornada abierta, campaña activa, primera disponibilidad para decisiones, versión, linaje y estado `partial / complete / revised / missing`. Cero confirmado y ausencia son estados distintos. `null` representa valor desconocido. |

Identificadores internos de operación e idempotencia se resuelven en sede antes de agregar. La extracción excluye nombres, contactos, CI, identificadores de pacientes, motivos clínicos y texto libre. Para medir demanda insatisfecha, conservar solicitudes/llegadas independientemente de capacidad y saldo. Un modelo de dosis aplicadas aprende la actividad registrada bajo las restricciones históricas.

## Adaptador HTTP de salida

`GET /api/v1/predictions?site_id=<id>&series_id=<id>&target_date=YYYY-MM-DD&horizon=1`

El host proporciona una identidad verificada con `forecast:read` y la lista de sedes asignadas. La API comprueba permiso y sede antes de acceder al repositorio y verifica que el registro corresponda a la clave solicitada. Un registro de aprobación independiente debe habilitar el modelo para la sede, serie, objetivo, versión, fuente y horizonte exactos. [Control de publicación](experiments/integracion-y-aprobacion.md). La respuesta es privada y lleva `Cache-Control: private, no-store`.

| HTTP y estado | Comportamiento |
| --- | --- |
| 200 `available` | Mostrar indicador, unidad, sede, origen, corte, horizonte en días, fecha objetivo, versión, fuente y calidad. La propiedad `kind` toma el valor `forecast`. |
| 200 `unavailable` | Mostrar que no hay pronóstico habilitado. El caso `future_origin` cubre artefactos con origen posterior a la consulta. `model_not_approved` indica ausencia de una decisión vigente. |
| 200 `stale` | Mostrar revisión/actualización pendiente. Respuesta sin valor cuando expira la vigencia o el objetivo ya pasó. |
| 400 `invalid_request` | Fecha o consulta incorrecta. |
| 401 `unauthenticated` / 403 `forbidden` | Solicitar autenticación o mostrar acceso restringido conforme al flujo del cliente. |
| 503 `error` | Informar fallo temporal y permitir reintento. La respuesta excluye detalles internos. |

Ejemplo **ficticio de contrato**, con valores y fechas ilustrativos.

```json
{
  "schema_version": "1.0",
  "kind": "forecast",
  "status": "available",
  "scope": {"type": "site", "id": "101"},
  "frequency": "daily",
  "series_id": "bcg-applied-doses",
  "metric": "applied_doses",
  "unit": "doses",
  "origin_at": "2030-01-04T05:00:00+00:00",
  "origin_date": "2030-01-04",
  "target_date": "2030-01-05",
  "horizon": 1,
  "model_version": "ejemplo-1",
  "artifact_sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
  "prediction": 120,
  "data_cutoff": "2030-01-04T03:00:00+00:00",
  "valid_until": "2030-01-05T18:00:00+00:00",
  "source": "ejemplo_agregado",
  "quality": {
    "status": "validated",
    "interval_available": false,
    "evidence_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "policy_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  }
}
```

El cliente deberá manejar una versión mayor desconocida como estado incompatible. Los datos observados y las evaluaciones históricas se consultan desde artefactos distintos de esta ruta de sedes. Los escenarios usan `kind: scenario` y conservan el rótulo hipotético. Administración y Coordinación son los roles propuestos para revisión de producto, sujetos a permiso efectivo y pertenencia a la sede. La identidad de red y la lectura de Supabase se probarán en integración.

## Simulación operativa

La demanda del escenario corresponde al volumen **adicional, aún sin compromiso**. Usar capacidad remanente tras compromisos y saldo utilizable bruto antes de restarlos. Revisar que no se cuenten reservas dos veces. Se calcula `stock_libre = max(0, utilizable − comprometido)`, `atención = min(demanda, stock_libre, capacidad)` y `brecha = demanda − atención`. Los empates muestran todos los factores limitantes. La entrada confirmada futura cuenta solo para la posición de inventario. Con un plazo explícito en días se calcula `umbral = consumo medio diario × plazo + seguridad` y `posición = utilizable + entrante confirmado − comprometido`.

Casos reproducibles en [scenarios.json](scenarios.json). Pasan de brechas de 30 a 20 y 0 dosis al variar primero stock y después capacidad. Para una decisión humana de reposición quedan por validar definiciones, plazos, presentación, desperdicio, cadena de frío, vencimiento y criterios de pedido. La [herramienta de planificación de sesiones de la OMS](https://www.who.int/publications/m/item/who-vaccination-session-planning-tool) sirve de referencia conceptual.

## Puntos de revisión con las áreas

| Área | Definición o acuerdo pendiente | Evidencia para cerrar |
| --- | --- | --- |
| Ciudadanía | Unicidad de solicitud y cita, cancelaciones, llegada con cita y cortes. | Diccionario y recorrido completo con datos de prueba. |
| Sedes y operación sanitaria | Alcance del stock utilizable, compromiso neto, cupos, horas/capacidad y momento del cierre. | Agregado anonimizado por sede y vacuna reconciliado con el piloto de operación. |
| Coordinación y web | Identidades, permisos, vigencia, versión, alcance de series y estados de pantalla. | Adaptador en Flutter/Supabase y prueba de extremo a extremo con usuarios de dos sedes. |
| Responsable de integración | Rama de destino y revisión del PR. | `integration/testing` disponible y autorización de publicación. |

La [especificación de integración](contracts/README.md) reúne los esquemas de intercambio, la política congelada y los requisitos para publicación.
