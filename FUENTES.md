# Fuentes del proyecto

Revisión del 30/11/2026. Contiene las fuentes propias del equipo y la revisión
de las 48 del documento externo «VacunaPlus — Normas, calidad, seguridad y
distribución» (@Jheferson, 30/11/2026).

Cada entrada lleva un estado:

- **Verificada** — se abrió y dice lo que se le atribuye.
- **Secundaria** — es prensa, blog o espejo; hay que reemplazarla por la fuente primaria antes de citarla en el informe.
- **No verificable** — no se pudo abrir (p. ej. `iso.org` responde 403).
- **Descartada** — se abrió y no respalda lo que se le atribuye.
- **Sin fuente** — se cita en el texto y no hay ningún enlace detrás.

## Fuentes propias (las únicas de campo, y el documento externo no las cita)

| Fuente | Qué aporta | Estado |
|---|---|---|
| [OPS — Aprendizajes de Bolivia en la implementación del RNVe (23/10/2026)](https://www.paho.org/es/noticias/23-10-2026-mas-alla-digitalizacion-aprendizajes-bolivia-implementacion-registro-nominal-1) | El RNVe ya es nacional; sus pendientes son operación sin conexión, interoperabilidad, cadena de frío y registro de no vacunación. Es la base del posicionamiento del proyecto. | Verificada |
| [SEDES La Paz — Puntos de vacunación contra la influenza](https://www.sedeslapaz.gob.bo/wp-content/uploads/2025/05/Puntos-de-Vacunacion-Influenza-SEDES-La-Paz.pdf) | CIES La Paz es punto registrado, **código SNIS 200029**, subsector ONG, 1er nivel. ~547 establecimientos en el municipio. | Verificada |
| Our World in Data — `daily_vaccinations_raw`, Bolivia | 589 días de dosis diarias reales (3/2/2021 – 7/10/2022). Preparado en `datos/afluencia_bolivia_diaria.csv`. Patrón: lun–vie ≈125 % del promedio, sáb 47 %, dom 25 %. Línea base MAE 2.297 (31 %). | Verificada |

## Revisión del documento externo

### Hallazgos que obligan a corregir el texto antes de usarlo

| Fuente | Problema | Estado |
|---|---|---|
| [supabase-flutter, issue #33](https://github.com/supabase/supabase-flutter/issues/33) | Describe bien la pérdida de sesión sin conexión, pero está **cerrado como resuelto el 30/09/2022** y el proyecto usa `supabase_flutter 2.10.3`. No sirve como riesgo vigente: hay que comprobarlo contra la versión actual. | Descartada como evidencia |
| [CodenameOne, issue #5665](https://github.com/codenameone/CodenameOne/issues/5665) | Se usa para la navegación «atrás» en API 36, pero es el rastreador de **otro framework** (Java, no Flutter), cerrado el 03/09/2026. Para una conducta de Android la fuente es `developer.android.com`. Además no aplica: VacunaPlus no usa `WillPopScope` ni `onBackPressed`. | Descartada |
| [CASRAI — Software as a Medical Device](https://www.casrai.org/guides/software-as-a-medical-device-samd) | No es organismo regulador ni de normalización, es un editor de contenido de referencia (cita fuentes primarias y declara no ser asesoría legal). Para la declaración «no es dispositivo médico» hay que citar el IMDRF y la 21st Century Cures §3060, que es lo que esa página cita. | Secundaria |
| [cdn.standards.iteh.ai — ISO/IEC 25010:2023](https://cdn.standards.iteh.ai/samples/78176/13ff8ea97048443f99318920757df124/ISO-IEC-25010-2023.pdf) | Espejo revendedor de normas, no ISO. | Secundaria |
| [median.co — requisito de API 36](https://median.co/blog/google-plays-target-api-level-requirement-for-android-apps) | Blog comercial, teniendo las páginas de soporte de Google en la misma lista. | Secundaria |
| [urgente.bo](https://www.urgente.bo/noticia/mientras-nuestros-datos-se-ofrecen-en-la-dark-web-bolivia-duerme-sin-ley-y-con-planes-de) · [xmslatam](https://xmslatam.com/bo/proteccion-datos-personales-bolivia/) · [ciberlatam](https://ciberlatam.com/noticias/bolivia-mantiene-tramite-pl-538) | Prensa y despachos de estudios jurídicos. Sostienen la adopción de la NB/ISO/IEC 27001:2023, el estado del PL-538 y el art. 130 CPE. Confirmar en IBNORCA y en la ficha de la Cámara. | Secundaria |
| [ISO/IEC 25010:2023](https://www.iso.org/standard/78176.html) · [ISO 27799](https://www.iso.org/ru/standard/62777.html) · [ISO/IEC 29110](https://www.iso.org/es/contents/data/standard/06/33/63371.html) | `iso.org` responde 403. **No se pudo verificar que la ISO 27799 tenga edición 2025**, como afirma el texto. Las dos últimas fichas están además en los subdominios `/ru/` y `/es/`, copiadas de resultados de búsqueda. | No verificable |
| Enlaces de Google con `?authuser=6` y `?authuser=8` | Pegados desde la sesión del autor; a otra persona le abren la cuenta equivocada o fallan. Quitar el parámetro. | Corregir |

### Normas citadas en el texto sin ningún enlace detrás

ISO/IEC 25023 · ISO/IEC/IEEE 29148 · ISO/IEC/IEEE 29119 · ISO/IEC/IEEE 12207 ·
ISO 9241-210 · SNOMED CT · IEC 62304 · ISO 14971, y la ISO/IEC 27001 solo vía
nota de prensa.

Son nueve. Citar una norma sin referencia es un flanco en la defensa: o se abre
la ficha y se cita, o se quita. Recomendación: conservar **ISO/IEC 25010:2023**
(con métricas medidas), **ISO/IEC/IEEE 29148** (requisitos con criterio de
aceptación), **OWASP MASVS** (lista de verificación) y **WCAG 2.2 AA**.

### Fuentes utilizables tal cual

| Fuente | Para qué |
|---|---|
| [Ley 3131 · Ministerio de Salud](https://www.minsalud.gob.bo/images/Documentacion/normativa/Ley%203131%20Ejercicio%20Mdico.pdf) · [Lexivox](https://www.lexivox.org/norms/BO-L-3131.html) | Secreto médico y custodia de la historia clínica. **Verificar el número de artículo en el texto antes de citarlo.** |
| [Ley 3300 de Vacunas](https://iin.oea.org/badaj/wp-content/uploads/2014/07/Ley%20N%c2%ba%203300.pdf) | Gratuidad, cadena de frío, almacén central. Preferir la Gaceta si se consigue. |
| [DS 1793 — Reglamento TIC](https://www.lexivox.org/norms/BO-RE-DSN1793.xhtml) · [DS 2514](https://bolivia.infoleyes.com/norma/5658/decreto-supremo-2514) · [AGETIC RA 0051/2017 (PISI)](https://www.cgii.gob.bo/sites/default/files/pisi/AGETIC-RA-0051-2017_aprobacion_pisi.pdf) · [DS 5468](https://www.lexivox.org/norms/BO-DS-N5468.xhtml) | Datos personales, firma digital y seguridad en el sector público. |
| [Ministerio de Salud — 19 enfermedades del PAI (26/07/2026)](https://www.minsalud.gob.bo/9319-el-rol-vital-de-las-vacunas-como-primera-linea-de-proteccion) · [Plan quinquenal PAI 2016-2020](https://www.gavi.org/fr/actualites/librarie-de-documents/comprehensive-multi-year-plan-bolivia-2016-2020spanish) | Lo más cercano a un esquema oficial publicado. **No hay tabla vigente en línea**: por eso el esquema de la app es configurable y está marcado como provisional. |
| [Guía de Vigilancia de ESAVI Bolivia 2021](https://docs.bvsalud.org/biblioref/2021/11/1348299/guia-vigilancia-esavi_op.pdf) | Notificación de eventos adversos; la app deriva al canal oficial, no clasifica causalidad. |
| [OPS — SNIS y curso HL7 (2021)](https://www.paho.org/es/noticias/21-10-2021-ministerio-salud-ops-fortalecen-sistema-nacional-informacion-snis-para) · [AGETIC IV-0344-2023](https://www.agetic.gob.bo/wp-content/uploads/2024/05/AGETIC-IV-0344-2023.pdf) | Dirección del Estado hacia HL7 y SNOMED-CT. |
| [OMS SMART Guidelines — DAK de inmunizaciones](https://smart.who.int/dak-immz/index.html) | Diccionario de datos y lógica de decisión; base de la exportación interoperable. |
| [HL7 FHIR R4 — Immunization](https://hl7.org/fhir/R4/Immunization) · [US Core Immunization (CVX)](https://hl7.org/fhir/us/core/2025Jan/StructureDefinition-us-core-immunization.html) | Modelo de datos objetivo. |
| [OMS VPPAG — GS1 en vacunas](https://dcvmn.org/wp-content/uploads/2019/01/who_vaccines_guideline.pdf) · [UNICEF/Gavi — requisito GS1](https://www.unicef.org/supply/stories/gavi-announcement-vaccine-manufacturer-gs1-compliance) | Lectura de lote y vencimiento por código. |
| [IMDRF — SaMD: definiciones clave](https://www.imdrf.org/docs/imdrf/final/technical/imdrf-tech-131209-samd-key-definitions-140901.pdf) | Fuente primaria para declarar que la app es software administrativo y de registro. |
| [Supabase — Row Level Security](https://supabase.com/docs/guides/database/row-level-security) | Lo que hay que probar antes de llamar «persistencia real» a la rama de Supabase. |
| [OWASP MASVS](https://github.com/OWASP/owasp-masvs/releases) · [MAS checklist](https://devguide.owasp.org/04-design/03-mas-checklist) | Lista de verificación de seguridad móvil. **Confirmar el número de controles antes de citarlo.** |
| [W3C — Novedades de WCAG 2.2](https://w3.org/WAI/standards-guidelines/wcag/new-in-22/) · [Deque](https://dequeuniversity.com/resources/wcag-2.2) | Criterios de accesibilidad aplicables. |
| [Google Play — API 36](https://support.google.com/googleplay/android-developer/answer/16555673) · [pruebas cerradas](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en) · [declaración de apps de salud](https://support.google.com/googleplay/android-developer/answer/13996367?hl=en) · [verificación de desarrolladores](https://developer.android.com/blog/posts/android-developer-verification-rolling-out-to-all-developers-on-play-console-and-android-developer-console) | Requisitos de distribución. |
| [OpenSRP Path / ZEIR](https://github.com/opensrp/opensrp-client-path) · [OpenSRP Immunization](https://github.com/OpenSRP/opensrp-client-immunization) · [DHIS2 Android Capture](https://dhis2.org/android/) · [guía DHIS2 de inmunización](https://docs.dhis2.org/en/implement/health/immunization/covid-19-vaccine-delivery/covid-19-electronic-immunization-registry/training-materials/android-user-guide.html) · [Android FHIR SDK](https://developers.google.com/open-health-stack/android-fhir/fhir-engine) · [EIR de Tanzania y Zambia](https://pubmed.ncbi.nlm.nih.gov/31440494/) · [Vaccinise](https://vaccinise.github.io/) | Estado del arte: registros electrónicos de vacunación sin conexión. |

## Preguntas abiertas (no hay fuente publicada; van por carta)

1. Requisitos del SEDES/PAI para habilitar un punto de vacunación en una ONG y para pilotear software en un establecimiento real.
2. Si el RNVe admite importación o expone algún servicio para sistemas de terceros. **Sin esto, el informe no puede afirmar que la app «exporta al registro oficial».**
3. Esquema del PAI vigente, con el número de resolución.
4. Si el portal SNIS de producción de servicios publica dosis del PAI por establecimiento y mes (insumo del modelo predictivo). El portal es ASP.NET y no se pudo leer automáticamente.
