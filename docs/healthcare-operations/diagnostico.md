# Gestión operativa de establecimientos, inmunización y logística

Fecha: 2026-12-07. Base inspeccionada: `d1d549e5fe78f615daf7bcde126cfbc9919101e9`. Rama: `feature/healthcare-operations`. Esta es una auditoría estática inicial, no evidencia de ejecución ni aprobación sanitaria.

## Fuentes del alcance

- [Plan de trabajo](https://docs.google.com/document/d/1GhjCowxp3BCMzP4BF1VMllo9JW0uZ93829nmJlG7fzY/edit)
- [Biblioteca técnica](https://docs.google.com/document/d/14YFL7mzpDNZpVN4AiYmEH__WB7Gu65xUbnoDpkf5gPE/edit)
- [Contratos y riesgos](https://docs.google.com/document/d/19MaS89zd7qQmAg-38lwZ0DGn4Ce1xbc3I8NY91PTHes/edit)
- [Entrega mínima y pruebas](https://docs.google.com/document/d/1GpqypEU9cBgLqRp5e866zApsu9zPUdv8w1kYOZn3g58/edit)

## Hallazgos reproducibles por inspección

Archivo SQL: `supabase/migrations/20261012194000_esquema_inicial.sql`.

| Hallazgo | Evidencia en base | Impacto / siguiente control |
|---|---|---|
| Estado operativo local | app/lib/core/app_store.dart, líneas 17–130: campañas, centros, stocks y vacunaciones en colecciones de ejemplo | No demostrar persistencia desde UI hasta base; separar demo y backend real. |
| Campaña y lote de distintos centros | SQL 272–291: valida vacuna, no igualdad de centro_id | Una salida puede afectar otra sede; probar y rechazar la discrepancia en servidor. |
| Autorización sin pertenencia a sede | SQL 23–31, 115–124, 208–221, 269–271 | Personal activo no implica autorización sobre toda sede; acordar relación usuario-sede y permisos mínimos. |
| Reintentos sin clave de idempotencia | SQL 253–261 y 293–307 | Riesgo de doble registro/descuento tras perder respuesta. |
| Mutaciones directas por RLS | SQL 208–221: políticas FOR ALL para personal | Pueden eludir flujo transaccional si los grants efectivos lo permiten; verificar con llamadas directas en staging. |
| Movimiento sin referencia estructurada al evento y responsable | SQL 102–109 y 304–306 | Dificulta auditoría y expone nombres en detalle; usar IDs, unidad, actor y referencia estructurados. |
| Disponibilidad incompleta | SQL 239–248 solo filtra saldo/vencimiento | No distingue habilitación, retención ni compromisos. |
| FEFO parcial | app/lib/screens/vaccination_registration_screen.dart, líneas 49–60 | Ordena por vencimiento en UI, sin criterio de desempate estable ni autorización de lote en servidor. |
| Identidad de centros en cliente | app/lib/models/entities.dart: Stock y VaccinationCenter; app/lib/core/app_store.dart 563–584 | Relaciones por nombre; coordinar contratos por ID existente de BD. |

La RPC actual ya bloquea el lote con FOR UPDATE, valida stock y registra vacunación, descuento y movimiento dentro de una función. No duplicar esa lógica: endurecerla de forma compatible, con pruebas. No inferir que los casos pasan sin ejecutar.

## Prioridades

1. SAL-01/02/04: acordar pertenencia a sede, atención, idempotencia, movimientos y permisos; conectar flujo real y probar rollback, concurrencia y reintentos.
2. SAL-07: acordar con ciudadanía y coordinación contrato de disponibilidad, cupos e identificadores; ML recibe agregados sin datos personales.
3. SAL-03: FEFO reproducible sobre lotes autorizados, sin declarar aptitud física.
4. SAL-05/06: catálogo y protocolos versionados (no publicar contenido clínico sin revisión), solicitud/despacho/recepción parcial y conciliación.
5. SAL-08–13: panel, cola, estados de campaña, reposición calculada con parámetros aprobados, no vacunación y cierre.

## Propuesta de contrato pendiente de coordinación

- Conservar identificadores bigint existentes y UUID de usuario; no migrar todas las tablas a UUID sin acuerdo.
- Actor desde sesión verificada, sede autorizada y hora de servidor; fechas operativas America/La_Paz.
- Vacunación: clave de operación única por actor, payload validado, respuesta recuperable, transacción que incluye evento, salida, atención y auditoría.
- Disponibilidad: separar total físico, retenido, utilizable y comprometido; cupos son capacidad de atención, no dosis. No descontar dosis por mera cita.
- Protocolos: estado borrador/aprobado/retirado, versión, fuente y revisor; no inventar reglas clínicas.

## Matriz de pruebas inicial

Todos los casos están **NO EJECUTADOS** en esta auditoría. Usar datos sintéticos; registrar commit, entorno, pasos, resultado observado y evidencia.

| Caso | Resultado esperado |
|---|---|
| CP-S01 | Una vacunación válida crea un evento, salida y actualización de atención. |
| CP-S02 | Fallo inducido de movimiento revierte toda la operación. |
| CP-S03 | Dos conexiones por última dosis: solo una confirma, saldo cero. |
| CP-S04 | Reintento idéntico devuelve resultado previo; payload distinto se rechaza. |
| CP-S05 | Rechazo de lote vencido, retenido, retirado, agotado o ajeno. |
| CP-S06 | FEFO excluye retenidos y desempata por ID. |
| CP-S07/08 | Recepción parcial idempotente, sin sobrepasar despacho. |
| CP-S09 | Acceso cruzado de sede denegado por API. |
| CP-S10–15 | No vacunación sin salida, renombrado estable, protocolo no aprobado oculto, cambios de campaña trazables, reconexión sin falso éxito y conciliación. |
| CP-S16–18 | Medición real, accesibilidad e integración de disponibilidad. |

## Estado y límites

No se aplicaron migraciones, no se modificó main y no se ejecutó Flutter ni PostgreSQL. Falta confirmar entorno de prueba, contratos compartidos, permisos de sede, fuentes sanitarias y acceso al kit ZIP. La rama integration/testing no estaba presente al consultar GitHub: no crearla ni fusionar sin coordinación. No usar datos reales de pacientes. Este diagnóstico no acredita el mínimo de integración.
