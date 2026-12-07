# Experiencia ciudadana y sistema de diseño — Plan de trabajo

Área: Experiencia ciudadana y sistema de diseño de VacunaPlus (La Paz y El Alto).
Rama: `feature/citizen-experience`, creada desde `main` en `d1d549e` (01/12/2026).
Requisitos: documentos 01–07 de la carpeta del área en Drive (CIT-01…CIT-11, MIN-01…MIN-08,
CP-01…CP-20, B-01…B-08).

Este plan describe **qué se va a hacer, en qué orden y cómo se comprueba**. No registra
resultados: cada prueba se anota en `pruebas.csv` solo después de ejecutarla.

---

## 1. Punto de partida (reproducido en `d1d549e`)

| # | Hallazgo | Evidencia | Requisito | Bloqueante |
|---|---|---|---|---|
| H-01 | La cita vive en memoria y se pierde al cerrar la app o al cambiar de sesión | `core/app_store.dart` (`myAppointment = null` en `signIn`, `enterAsGuest`, `signOut`); aviso en `screens/my_appointment_screen.dart` | CIT-09, MIN-05 | B-01 |
| H-02 | Capacidad fija de 6 personas por franja para todos los centros | `core/app_store.dart:567` (`slotCount(center, slot) < 6`) | CIT-09, MIN-06 | B-02 |
| H-03 | Centros, lotes, campañas y citas se relacionan por **nombre** del centro | `Stock.center`, `Appointment.center`, `Campaign.center` son `String`; `stock.center == center.name` | CIT-11, CP-11 | B-07 |
| H-04 | El código de reserva (`VP-XXXX`) se deriva de un hash FNV de datos visibles: es predecible y es la única referencia de la cita | `AppStore.reserve` | CIT-09, MIN-05 | B-03 |
| H-05 | La reserva exige nombre de dos palabras (el doc. 03 pide no imponerlo) | `AppStore.reserve` (`split(...).length < 2`) | CIT-11 | — |
| H-06 | Capacidad de atención y existencias de vacuna mezcladas: sin lote disponible no se puede reservar | `AppStore.canBook` (`availableStocks.any(...)`) | CIT-09 | — |
| H-07 | Modo oscuro simulado invirtiendo toda la app, incluidos mapa y fotos | `app.dart` (`builder:` con `ColorFiltered(darkColorFilter)`) | CIT-03, MIN-01, CP-18 | B-06 |
| H-08 | Sin tokens: 132 `fontSize` y 23 colores literales repartidos en 10 archivos | `grep -rn "fontSize:\|Color(0x" app/lib` | CIT-03 | B-06 |
| H-09 | Inicio ciudadano en un único scroll: saludo, turno, filtros, mapa, campañas, centros y aviso | `screens/citizen_home_screen.dart` | CIT-05, MIN-02 | — |
| H-10 | Tres centros de ejemplo con coordenadas aproximadas, sin marca de «dato de prueba» | `AppStore` (datos semilla), `supabase/seed.sql` | CIT-07, MIN-03 | B-04 |
| H-11 | «Espera estimada» calculada con una fórmula local y mostrada al ciudadano como dato | `AppStore.estimatedWait`, `citizen_home_screen.dart:350`, `centers_map.dart:362` | MIN-07 | B-04 |
| H-12 | Las rutas del personal no comprueban la sesión: un invitado abre `#/turnos` y ve nombre y CI de quienes reservaron | `app.dart` (`/turnos`, `/patients`, `/home`, …); solo `/turnos/atrasados`, `/users`, `/esquema` y `/predictive-analysis` tienen guarda | CIT-11, CP-13 | B-03 |
| H-13 | El estado de campaña usa `DateTime.now()` del dispositivo, no el reloj del servidor ni `America/La_Paz` | `models/entities.dart:17` | CIT-11 | — |
| H-14 | Sin estados de carga, error, sin conexión ni datos desactualizados: todo es síncrono en memoria | pantallas ciudadanas | CIT-10, MIN-07 | B-05 |
| H-15 | No hay tablas de franjas, citas ni fotos en Supabase; solo se usa Auth | `supabase/migrations/20261012194000_esquema_inicial.sql` | MIN-05 | B-01 |

`diagnostico.md` amplía cada hallazgo con pasos de reproducción, captura «antes» y estado final.

## 2. Coordinación con las otras ramas

Ninguna rama de otra área está en `main`. Revisado el 07/12/2026:

| Rama | Toca algo nuestro | Acuerdo necesario |
|---|---|---|
| `feature/regional-management` | Añade `centros.municipio` (`La Paz`/`El Alto`), roles `Coordinador` y `Responsable de sede`, 4 migraciones `20261207150000…180000`; modifica `login_screen.dart` y `app.dart` | Nuestra migración va **después** (`2026121…`) y usa `add column if not exists municipio` con la misma restricción, para funcionar en cualquier orden de fusión. Pasar la pantalla de nueva contraseña a los componentes del DS, con su responsable |
| `feature/healthcare-operations` | Esquema `operaciones_privadas` con funciones públicas `sal_*`; «no altera citas del módulo ciudadano»; modifica `app.dart` | Seguimos su mismo patrón (esquema privado + RPC pública). La capacidad de atención es del área sanitaria (doc. 01): creamos la tabla y la función de configuración por sede y acordamos que su panel la administre |
| `feature/predictive-engine` | `page_shell.dart` (+parámetro `maxWidth`) | Conservar `maxWidth` al migrar `PageShell` a tokens |

Regla para archivos compartidos (`theme.dart`, `common.dart`, `page_shell.dart`, `app.dart`):
**solo cambios compatibles**. Las constantes `ink`, `green`, `mint`, `muted` y los widgets actuales
siguen existiendo, ahora alimentados por los tokens, para que el código de las otras ramas compile
sin tocarlo.

## 3. Decisiones

| ID | Decisión | Por qué |
|---|---|---|
| D-01 | **Consultar sin cuenta; reservar con cuenta** (Google o correo de Supabase Auth). Decidida el 07/12/2026 | MIN-05: «código visible no equivale a autorización». La cuenta permite recuperar, cancelar y reprogramar desde otro dispositivo sin exponer el CI |
| D-02 | Design System en PR anticipado (`feature/design-system` → `main`) y la UX ciudadana encima. Decidida el 07/12/2026 | CIT-03 y MIN-01 piden el DS **primero** para que las demás áreas avancen |
| D-03 | Esquema privado `ciudadania` + funciones públicas `cit_*` con `security definer` | Mismo patrón que `operaciones_privadas`/`sal_*`; el cliente no escribe tablas directamente |
| D-04 | Iconos: Material Symbols (Apache 2.0, ya incluido) como familia general + Healthicons (CC0) solo para símbolos sanitarios, mediante `flutter_svg` | Doc. 02: una familia general y solo los símbolos sanitarios necesarios |
| D-05 | Tipografía: se mantiene Roboto (`VacunaSans`, Apache 2.0, ya incluida) con una escala definida | Buena legibilidad en pantallas pequeñas, sin dependencia nueva |
| D-06 | Modo oscuro con `darkTheme` y `ThemeMode`; mapa y fotos sin filtros | Doc. 02 y MIN-01 prohíben invertir imágenes y mapas |
| D-07 | GPS con `geolocator`, solo al pulsar «Usar mi ubicación»; sin guardar la posición | Doc. 03, CP-02 |
| D-08 | Agrupar marcadores (`flutter_map_marker_cluster`) solo si el directorio real lo necesita | Evitar dependencias sin necesidad |
| D-09 | Modo demo explícito y separado: `DemoCitizenRepository` muestra «Datos de demostración» en toda pantalla | Doc. 03 y B-01 |

## 4. Etapas

### Etapa 0 — Entorno y línea base
1. Instalar Flutter 3.44.x (lo exige el README) y ejecutar `flutter analyze`, `flutter test`,
   `flutter build web` en `d1d549e`. Guardar la salida real en `evidencias/linea-base.md`.
2. Levantar Supabase local (`npx supabase start`) y comprobar que las migraciones actuales cargan.
3. Capturas «antes» de Inicio, Explorar, ficha de centro, reserva y Mi turno a 390 px, en claro y oscuro.

### Etapa A — Diagnóstico y Design System v0.1 (CIT-01, CIT-03; MIN-01)
**Estructura**

```
app/lib/design_system/
  tokens.dart        colores semánticos (ThemeExtension VpColors, claro y oscuro),
                     espaciado (4, 8, 12, 16, 24, 32), radios, tamaño táctil (48), elevación
  typography.dart    escala de texto sobre Roboto
  theme.dart         appTheme(Brightness) a partir de los tokens
  icons.dart         VpIcons: Material Symbols + Healthicons
  components/        botones, campos, tarjetas, badge de estado (icono + texto),
                     avisos (info, éxito, advertencia, error, sin conexión, desactualizado),
                     estado vacío, estado de error con reintento, carga y esqueleto,
                     encabezado de sección, filtros, navegación inferior
  design_system.dart exporta todo
app/lib/screens/design_system_gallery_screen.dart   catálogo navegable en /design-system
```

**Pasos**
1. `diagnostico.md` con H-01…H-15 y lo que aparezca al recorrer todas las pantallas.
2. Tokens con contraste comprobado por cálculo (≥ 4.5:1 en texto normal) en ambos temas.
3. `core/theme.dart` delega en el DS y conserva sus constantes (compatibilidad).
4. `app.dart`: `theme`, `darkTheme`, `themeMode`; se elimina el `ColorFiltered`.
5. `widgets/common.dart` y `page_shell.dart` pasan a usar tokens sin cambiar su API.
6. Galería con cada componente en todos sus estados y en ambos temas.
7. Pantalla de otra área con los componentes: Perfil (`profile_screen.dart`), que es común a todos
   los roles, coordinándolo con el equipo.
8. `design-system.md`: guía de adopción, tabla de tokens, licencias de fuente e iconos
   (`iconos.csv`).
9. Pruebas: `meetsGuideline` (tamaño táctil, etiquetas, contraste) en la galería en ambos temas;
   texto al 200 % sin desbordes; regresión de las pruebas existentes.
10. PR del Design System v0.1.

### Etapa B — Inicio, exploración, fichas y directorio (CIT-04…CIT-08; MIN-02, MIN-03, MIN-04)
**Navegación ciudadana** (hipótesis a probar con usuarios, doc. 02):
`Inicio · Explorar · Mis citas · Perfil` en una barra inferior propia de la vista ciudadana.

- **Inicio**: una acción principal («Buscar dónde vacunarme»), la próxima cita si existe y hasta tres
  campañas vigentes con «Ver todas». Nada más.
- **Explorar**: buscador (vacuna, centro, zona), selector La Paz / El Alto, alternancia Mapa / Lista
  sincronizados, un solo botón de filtros, «Usar mi ubicación» opcional. La lista es la alternativa
  accesible al mapa.
- **Ficha de centro**: lo esencial arriba (abierto ahora, servicio de vacunación activo o no, vacunas
  ofertadas sin cantidades, horario del servicio, «Reservar», «Cómo llegar», «Llamar»); debajo, bajo
  demanda: referencias, accesibilidad, galería manual con descripciones, fuente y fecha de
  verificación. Un dato que falta dice «Sin información, confirma con el centro».
- **Ficha de campaña**: población destinataria, vigencia, requisitos, centros donde se ofrece y estado
  (incluida «Suspendida»).
- **Consulta de vacunas**: solo contenido de `contenido_publico` con fuente, versión y estado
  «aprobado»; lo pendiente se muestra como pendiente (CP-15).
- Se retira la «espera estimada» hasta que exista un dato real (H-11).

**Datos**
1. Migración `ciudadania_directorio`: en `centros`, identificador estable, `codigo_snis`, `municipio`
   (compatible con regional), `zona`, `referencia`, `telefono`, `ubicacion geography(Point,4326)` con
   índice espacial, `fuente_url`, `fecha_verificacion`, `estado_verificacion`
   (`verificado` / `pendiente` / `dato_prueba`), `ofrece_vacunacion`; tablas `horarios_servicio`,
   `fotos_centro` (Storage con tipos y tamaño limitados, CP-14) y `contenido_publico` versionado.
2. Proyecciones públicas para `anon` (vistas o funciones `cit_*`) sin lotes, pacientes ni personal.
3. `datos/centros_verificacion.csv` + `scripts/citizen/importar_centros.py`: solo publica como
   confirmado lo verificado; lo demás entra como `pendiente` o `dato_prueba` y la app lo marca.
4. Investigación del directorio en las fuentes del doc. 03 (GAMLP, Geoestadístico, GAMEA, SNIS),
   con meta de 5 establecimientos por municipio. Las filas que no se confirmen quedan como
   «pendiente», nunca como reales.

**Flutter**
- `app/lib/citizen/data/`: `CitizenRepository` (interfaz), `SupabaseCitizenRepository`,
  `DemoCitizenRepository`; modelos con IDs (`CitizenCenter`, `CitizenCampaign`, `Slot`,
  `CitizenAppointment`).
- `CitizenController` (`ChangeNotifier`) con estados `cargando · listo · vacío · error ·
  sin conexión · desactualizado`; copia local de la última consulta pública con su hora.
- Se reutiliza `CentersMap`; los marcadores distinguen «centro abierto» de «servicio activo» con
  forma e icono, no solo color.

### Etapa C — Citas con backend (CIT-09, CIT-10, CIT-11; MIN-05, MIN-06)
**Migración `ciudadania_citas`**
- `agenda_servicio` (centro, vacuna opcional, día, apertura, cierre, duración y **capacidad por
  franja**, configurable por sede) y `franjas` (inicio, fin, capacidad, reservadas, estado
  `activa` / `suspendida`, `check (reservadas between 0 and capacidad)`, `unique(centro, vacuna, inicio)`).
- `citas` (UUID, `ciudadano_id → auth.users`, franja, vacuna, campaña, nombre, documento, código
  visible aleatorio, estado `confirmada · cancelada · llegada · atendida · no_asistio · no_vacunado`,
  `clave_idempotencia`, `reprogramada_desde`) con `unique(ciudadano_id, clave_idempotencia)` y una
  sola cita confirmada por persona y vacuna.
- `citas_historial` con cada cambio de estado.
- Funciones:
  - `cit_franjas(centro, desde, hasta)`: para `anon`, solo cupos restantes.
  - `cit_reservar(franja, vacuna, nombre, documento, clave)`: identidad desde `auth.uid()`;
    repetir la misma clave devuelve la misma cita; `select … for update` sobre la franja; valida
    franja futura con el reloj del servidor en `America/La_Paz`, centro activo, servicio activo,
    campaña vigente y no suspendida; **no descuenta inventario**.
  - `cit_mis_citas()`, `cit_cancelar(cita)` (libera el cupo y conserva el historial).
  - `cit_reprogramar(cita, franja_nueva, clave)`: bloquea ambas franjas en orden fijo; si falla el
    destino, la cita original queda intacta.
  - `cit_marcar_estado(cita, estado)`: solo personal de la sede.
  - `cit_configurar_agenda(...)`: personal de la sede (a coordinar con el área sanitaria).
- RLS: cada ciudadano lee solo sus citas; nadie escribe tablas directamente; `anon` sin acceso a citas.

**Flutter**
- Reserva en 4 pasos: servicio → día y franja (cupos del servidor) → persona → revisión y confirmar.
- La clave de idempotencia (UUID v4 con `Random.secure`) se guarda antes de enviar. Ante timeout o
  falta de red la pantalla dice «Verificando tu reserva…» y reconcilia con la misma clave; **nunca
  muestra «confirmada» sin respuesta del servidor**.
- Mis citas: próximas e historial, cancelar y reprogramar; se recupera al reabrir porque se lee del
  servidor con la sesión.
- Guardas de ruta para las pantallas del personal (H-12), sin cambiar su contenido.
- Validaciones coherentes en las tres capas (Flutter, función, restricciones); nombres Unicode y
  compuestos sin exigir dos palabras.

### Etapa D — Pruebas, evidencia y PR (CIT-11; MIN-07, MIN-08)
- **SQL** (`supabase/tests/citizen_*.sql`): restricciones, RLS con anónimo, propietario y otro usuario,
  idempotencia, reprogramación fallida, payload manipulado (CP-11…CP-14).
- **Concurrencia real** (`scripts/citizen/prueba_ultimo_cupo.py`): N pares de conexiones
  PostgreSQL compiten por el último cupo y se cuentan confirmaciones y capacidad final (CP-05, CP-06),
  siguiendo el patrón de `pruebas_concurrencia.py` del área sanitaria.
- **Flutter**: repositorio con RPC simulada (éxito, timeout, error, sin red), flujo de reserva,
  estados, accesibilidad y texto al 200 % (CP-06, CP-10, CP-16…CP-19).
- **Usuarios** (CP-20): guion de 4 tareas para 5 participantes; resultados en `estudio_usuario.csv`.
- Capturas antes/después a 390 px y en escritorio, claro y oscuro; grabación breve del escenario A.
- `matriz-aceptacion.md` con MIN-01…MIN-08 y B-01…B-08: estado, commit, prueba y evidencia.

## 5. Matriz requisito → etapa → prueba

| Requisito | Etapa | Pruebas |
|---|---|---|
| CIT-01 | A | — (diagnóstico con evidencia) |
| CIT-02 | B, D | CP-20 |
| CIT-03 / MIN-01 | A | CP-16, CP-17, CP-18 |
| CIT-04 | B | — (contratos y fuentes acordados) |
| CIT-05 / MIN-02 | B | CP-01, CP-02, CP-20 |
| CIT-06 / MIN-04 | B | CP-03, CP-04, CP-14 |
| CIT-07 / MIN-03 | B | CP-01, CP-02 |
| CIT-08 | B | CP-15 |
| CIT-09 / MIN-05, MIN-06 | C | CP-05…CP-10 |
| CIT-10 / MIN-07 | B, C | CP-10, CP-19 |
| CIT-11 | C, D | CP-11…CP-13 |
| MIN-08 | D | todas |

## 6. Archivos de esta carpeta

```
docs/citizen-experience/
  PLAN.md                este documento
  diagnostico.md         hallazgos con reproducción y antes/después
  design-system.md       guía de adopción y tokens
  decisiones/            un registro por decisión (plantilla del kit)
  iconos.csv             procedencia y licencia de cada icono
  investigacion_ux.csv   comparación de al menos tres flujos de referencia
  estudio_usuario.csv    resultados anónimos de las pruebas con usuarios
  pruebas.csv            CP-01…CP-20 con resultado real
  matriz-aceptacion.md   MIN y B con estado y evidencia
  evidencias/            capturas, salidas de comandos, grabación
```

## 7. Lo que depende de otras personas

| Qué | Quién | Sin eso |
|---|---|---|
| Verificar centros por teléfono o visita y conseguir fotos autorizadas | Responsable del área | Los centros se publican como «pendiente» o «dato de prueba» |
| 5 participantes para la prueba de usuarios | Responsable del área | CP-20 queda «no ejecutada» |
| Contenido sanitario aprobado (requisitos, preguntas frecuentes) | Área sanitaria / SEDES | Se muestra «Confirma con el centro» |
| Orden de migraciones y columna `municipio` | Regional (G. Rodríguez) | Riesgo de conflicto al fusionar |
| Quién configura la capacidad de cada sede | Área sanitaria (JOGE5) | Se configura por SQL en el entorno de pruebas |
| Pantalla de otra área con el DS | Responsable de esa pantalla | MIN-01 incompleto |
| Revisión del PR por otro miembro | Equipo | No se puede dar por aceptado |
