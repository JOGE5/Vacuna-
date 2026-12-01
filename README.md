# VacunaPlus — Interfaces Flutter

Entrega basada en las 15 pantallas del PDF de referencia. Cada pantalla tiene su propio archivo Dart. `main.dart` solo inicia la aplicación; `app.dart` configura tema y rutas. Incluye un menú adicional «Más» para acceder a las secciones administrativas.

## Ejecutar

Requiere Flutter 3.44 o posterior (comprobado con Flutter 3.44.9 y Dart 3.12.2). Los paquetes del mapa (`flutter_map`, `url_launcher`) no funcionan con versiones anteriores: si `flutter pub get` falla, ejecuta `flutter upgrade`.

```bash
cd app
flutter pub get
flutter run -d chrome
```

Para Android, inicia un emulador o conecta un dispositivo y ejecuta `flutter run`. Se comprobaron la compilación web y un APK de depuración (`flutter build apk --debug`). En el teléfono la app se llama «VacunaPlus» (`com.vacunaplus.app`). `minSdk` está fijado en 26 (Android 8), que es lo que compromete el informe; el valor que trae Flutter es 24 y aceptaría Android 7.

Credenciales de demostración (locales, sin base de datos):

| Correo | Contraseña | Rol |
| --- | --- | --- |
| `ana.torres@example.com` | `salud123` | Personal de salud |
| `carlos.rojas@example.com` | `admin123` | Administrador |
| `elena.vargas@example.com` | `salud123` | Personal de salud (inactivo: se rechaza) |

Otro correo o contraseña muestra «Correo o contraseña incorrectos». Inicio y Perfil muestran al usuario que inició sesión; «Cerrar sesión» la termina.

Sin cuenta del personal, «Entrar como invitado» abre la vista ciudadana. «Continuar con Google» avisa que se activa al conectar Supabase.

### Autenticación y Supabase

Las credenciales están en `LocalAuthService` (`app/lib/core/auth_service.dart`), que implementa la interfaz `AuthService` (`signIn`, `signInWithGoogle` y `signOut`). Para conectar Supabase se crea otra implementación de `AuthService` que devuelva un `AppUser` (con el `id` del usuario de Supabase) o lance `AuthException` con el mensaje a mostrar, y se pasa en `app/lib/app.dart`: `AppStore(auth: SupabaseAuthService())`. Las pantallas no cambian. `AppStore.signIn` rechaza además a los usuarios marcados como inactivos en Gestión de usuarios.

## Organización y navegación

| N.º | Pantalla / archivo en `app/lib/screens/` | Ruta |
| --- | --- | --- |
| 01 | `login_screen.dart` | `/` |
| 02 | `dashboard_screen.dart` | `/home` |
| 03 | `campaign_list_screen.dart` | `/campaigns` |
| 04 | `create_campaign_screen.dart` | `/campaign/new` |
| 05 | `campaign_detail_screen.dart` | `/campaign/detail` |
| 06 | `edit_campaign_screen.dart` | `/campaign/edit` |
| 07 | `patient_registration_screen.dart` | `/patient/new` |
| 08 | `patient_list_screen.dart` | `/patients` |
| 09 | `vaccination_registration_screen.dart` | `/vaccination` |
| 10 | `vaccination_history_screen.dart` | `/history` |
| 11 | `inventory_screen.dart` | `/inventory` |
| 12 | `centers_screen.dart` | `/centers` |
| 13 | `reports_screen.dart` | `/reports` |
| 14 | `users_screen.dart` | `/users` |
| 15 | `profile_screen.dart` | `/profile` |
| + | `more_screen.dart` | `/more` |
| + | `citizen_home_screen.dart` (vista ciudadana) | `/explorar` |
| + | `my_appointment_screen.dart` (turno del ciudadano) | `/mi-turno` |
| + | `appointments_screen.dart` (turnos del personal) | `/turnos` |
| + | `predictive_analysis_screen.dart` (prototipo visual) | `/predictive-analysis` |
| + | `schedule_screen.dart` (esquema de vacunación, Administrador) | `/esquema` |

La barra inferior abre Inicio, Campañas, Pacientes y Más. El menú Más conecta Inventario, Centros, Reportes, Esquema de vacunación, Usuarios y Perfil. Los botones «Ver detalle» seleccionan una campaña; «Editar campaña» reutiliza un formulario compartido con datos precargados. Desde Pacientes, «Ver historial» y «Registrar vacunación» conservan el paciente seleccionado. Las flechas regresan con `Navigator.pop`; la barra inferior cambia la sección principal y limpia la pila. Entrar y cerrar sesión también limpian la pila. Debajo del inicio de sesión, «¿Buscas dónde vacunarte?» lleva a la vista ciudadana, que no tiene acceso a las pantallas del personal.

`widgets/` contiene tarjetas, botones, búsquedas, pestañas, campos, selector de fechas, gráficos, diálogo de edición, formulario de campaña compartido y el mapa (`centers_map.dart`). `core/` contiene el tema, los validadores, la autenticación y el estado observable. `models/` contiene las entidades.

## Vista ciudadana y mapa

La vista ciudadana (`/explorar`) muestra dónde vacunarse: un mapa con los puntos de vacunación (verde abierto, gris cerrado), filtros por vacuna disponible, campañas vigentes y la lista de centros. Al tocar un marcador, una campaña o un centro se abre su ficha con horario, campañas, vacunas disponibles y «Cómo llegar», que abre la ruta en Google Maps (los enlaces de Google Maps no necesitan clave de API). En el personal, Centros → Mapa muestra lo mismo y «Añadir centro» pide marcar la ubicación en el mapa.

El mapa usa OpenStreetMap con `flutter_map`, igual que La Selva (allí con Leaflet). Cada centro necesita latitud y longitud (`lat`, `lng`); los tres de ejemplo tienen coordenadas aproximadas en La Paz.

**Sin internet:** centros y campañas siempre se ven y los marcadores se dibujan igual. En Android, las zonas del mapa ya vistas se guardan en el teléfono y siguen vigentes 30 días; cuando una zona no carga, aparece «Sin conexión» debajo del mapa. En el navegador depende de la caché del navegador.

**Condiciones de OpenStreetMap:** sus servidores son donados y aptos para uso ligero (proyecto y presentación). La app se identifica con `mapUserAgent` en `centers_map.dart`, que debe coincidir con `applicationId` en `android/app/build.gradle.kts`, y muestra «© OpenStreetMap contributors». Para uso real con muchos usuarios, cambia de proveedor sin tocar código: `flutter run --dart-define=MAP_TILE_URL=https://…/{z}/{x}/{y}.png` (MapTiler, Stadia, OpenFreeMap u otro).

## Análisis predictivo (prototipo visual, datos simulados)

> **Esta pantalla no contiene un modelo de predicción.** Las cifras de afluencia están escritas a mano en
> `app/lib/core/mock_prediction_data.dart`; no salen de ningún Random Forest entrenado ni de los registros de la app.
> No deben usarse para planificar personal, dosis ni horarios, y al presentarla hay que decirlo en voz alta.
>
> Lo único que no es invención es **la forma de la semana**: desde el 30/11/2026 las barras siguen la proporción real
> de la serie nacional de dosis diarias (lunes a viernes ~125 % del promedio, sábado 47 %, domingo 25 %). Las
> magnitudes siguen siendo ilustrativas de un punto de vacunación.

`/predictive-analysis` ilustra **cómo se vería** un análisis de afluencia por día: resumen semanal, gráfico de barras
con el día de mayor afluencia, las variables que podrían alimentar el modelo y un diagrama de cómo un bosque
aleatorio promedia las estimaciones de sus árboles. La pantalla lleva un aviso visible con esta misma advertencia.

Solo la ven Administrador y Coordinador (`AppStore.canViewPredictiveAnalysis`); para otros roles la ruta devuelve
«Más». Para convertirla en algo real haría falta exportar el historial de vacunaciones, entrenar y validar un modelo
con datos propios, y recién entonces sustituir `mock_prediction_data.dart` por esa fuente.

La pantalla lista entre sus variables las tres de rezago (dosis del día anterior, del mismo día de la semana pasada
y promedio de los últimos 7 días) porque sin ellas el bosque no sigue la tendencia de una campaña, y el panel
«Estado del modelo» deja a la vista qué falta: entrenamiento, validación y las métricas.

`datos/afluencia_bolivia_diaria.csv` (589 días reales de dosis diarias en Bolivia, 3/2/2021 a 7/10/2022, derivado de
[Our World in Data](https://github.com/owid/covid-19-data/blob/master/public/data/vaccinations/vaccinations.csv))
sirve para entrenar y validar el método mientras no haya datos del centro piloto. Medido sobre esa serie con
partición temporal, la línea base a batir es predecir el mismo día de la semana anterior: MAE de 2.297 dosis, el
31 % del promedio del periodo. Un bosque alimentado solo con variables de calendario no la alcanza; necesita
variables de rezago (dosis de ayer, de hace 7 días, media móvil).

## Base de datos local (Supabase)

`supabase/` contiene la base de datos para correr en este equipo con Docker: PostgreSQL con la API y el inicio de sesión de Supabase. Las mismas migraciones sirven luego para un proyecto de Supabase en la nube (`npx supabase db push`).

```bash
npx supabase start      # primera vez: descarga imágenes, crea tablas y carga datos de ejemplo
npx supabase status     # URL de la API y claves
npx supabase db reset   # vuelve a crear las tablas y los datos de ejemplo
npx supabase stop
```

- Panel (Studio): http://127.0.0.1:54323 · API: http://127.0.0.1:54321 · PostgreSQL: `postgresql://postgres:postgres@127.0.0.1:54322/postgres`.
- Esquema en `supabase/migrations/`; datos de ejemplo (los mismos de la app) en `supabase/seed.sql`.
- Tablas: `vacunas` (catálogo común de campañas y lotes), `centros` (con `lat` y `lng` para el mapa), `campanas`, `pacientes`, `lotes`, `vacunaciones`, `movimientos` y `perfiles` (personal y ciudadanos, ligados a Supabase Auth).
- Las cuentas del personal tienen las mismas credenciales del inicio de sesión de la app. Toda cuenta nueva (por ejemplo, un ciudadano con Google) se crea como «Ciudadano»; solo un administrador cambia roles o desactiva cuentas.
- Seguridad por filas: invitados y ciudadanos leen centros, campañas y vacunas; pacientes, vacunaciones, lotes y movimientos son solo del personal activo.
- Funciones: `registrar_vacunacion` valida y registra una aplicación en un paso (lote con dosis y sin vencer, vacuna del lote igual a la de la campaña, campaña no finalizada; descuenta la dosis, suma a la campaña y deja el movimiento); `registrar_entrada` suma dosis a un lote; `vacunas_disponibles` da, sin cantidades, qué vacunas hay en cada centro para la vista ciudadana.

**Para conectar la app** (paquete `supabase_flutter`): usar la URL de la API (en el emulador de Android `http://10.0.2.2:54321`; en un teléfono real, la IP del equipo en la red local) y la clave pública de `npx supabase status`. `SupabaseAuthService` debe leer el perfil para conocer el rol y rechazar cuentas inactivas, como hace hoy `AppStore.signIn`. Google se activa en `supabase/config.toml` (`[auth.external.google]`) con las credenciales de Google Cloud en variables de entorno. Para seguir viendo datos sin internet, conviene guardar en el teléfono la última copia de centros y campañas.

## Validaciones

| Formulario | Reglas |
| --- | --- |
| Inicio de sesión | Correo con formato válido; contraseña de al menos seis caracteres; credenciales registradas y usuario activo. Botón para mostrar/ocultar contraseña. |
| Crear/editar campaña | Nombre y descripción obligatorios; nombre único; vacuna, población, centro y responsable obligatorios; fechas requeridas; fecha final igual o posterior a la inicial; meta entera positiva y nunca inferior a las dosis ya aplicadas. |
| Nuevo paciente | Nombre, apellido, documento, nacimiento y sexo obligatorios; documento de 5–25 caracteres y no duplicado; nacimiento sin fechas futuras; teléfono opcional con formato básico. |
| Registrar vacunación | Selección de campaña, vacuna, dosis, centro y responsable; lote obligatorio y existente para esa vacuna y centro; disponibilidad positiva; lote no vencido en la fecha indicada; fecha de aplicación requerida sin fechas futuras; próxima cita opcional, posterior a la aplicación. |
| Usuarios / perfil | Nombre requerido; correo válido y único. |
| Entrada de inventario | Lote y cantidad obligatorios; entero positivo; lote existente. |
| Añadir centro | Nombre, dirección y horario obligatorios; ubicación marcada en el mapa. |

Los errores se muestran debajo del campo; no se guarda el formulario inválido. Al guardar se actualizan las listas en memoria y se muestra una confirmación. Registrar una vacunación añade un elemento al historial, descuenta una dosis del lote, incrementa las dosis de la campaña y registra un movimiento.

## Prueba manual breve

1. Pulsa Ingresar sin datos: aparecen errores. Prueba una contraseña incorrecta: se rechaza. Ingresa con `ana.torres@example.com` / `salud123`.
2. Abre Campañas → Crear campaña; verifica que una fecha final anterior al inicio y una meta de cero impidan guardar. Completa y guarda una campaña válida: aparece en la lista.
3. Abre Pacientes → Nuevo paciente; usa `CI 6842917`: se rechaza por duplicado. Usa un documento distinto, completa los campos y guarda.
4. Desde ese paciente registra una aplicación con vacuna «Influenza estacional», lote `INF-2601` y centro «Centro San Martín». Selecciona una campaña, dosis y responsable; usa una fecha de aplicación no futura y anterior al vencimiento del lote.
5. Consulta su historial y revisa la cantidad del lote en Inventario → Movimientos.
6. Usa búsquedas y filtros, edita una campaña, crea un usuario y cambia el interruptor de notificaciones.
7. Cierra sesión y pulsa «Entrar como invitado»: filtra por vacuna, toca un marcador y prueba «Cómo llegar». Con el modo avión activado, los centros y campañas siguen visibles.

## Reglas clínicas y esquema de vacunación

El registro de una dosis no comprueba solo el lote. `app/lib/core/esquema_vacunacion.dart`
evalúa cada aplicación contra un esquema editable y devuelve hallazgos de dos
gravedades: **bloqueo**, que impide guardar, y **aviso**, que deja guardar y
queda escrito en el registro y visible en el historial.

| Regla | Gravedad | Por qué |
|---|---|---|
| Lote vencido, retirado o sin existencias | Bloqueo | Ley 3300: uso eficiente y cadena de frío |
| Dosis ya registrada | Bloqueo | Evita la revacunación que el RNVe busca reducir |
| Revacunación antes de que venza la dosis anterior | Bloqueo | Las vacunas estacionales se repiten por campaña, no a demanda |
| Intervalo menor al mínimo desde la dosis previa | Bloqueo | Esquema de vacunación |
| Edad menor a la mínima o mayor a la máxima | Bloqueo | Esquema de vacunación |
| Falta la dosis previa | Aviso | Puede constar en el RNVe y no aquí: bloquear dejaría sin atender a quien sí la tiene |
| Persona sin fecha de nacimiento | Aviso | No se puede comprobar la edad |
| Vacuna fuera del esquema | Aviso | Se registra y queda señalada para revisión |

El esquema es **dato, no código**: `/esquema` lo edita sin recompilar. Los
valores que trae son **provisionales de maqueta** y la pantalla lo advierte: la
última versión publicada de «Normas y Procedimientos del PAI» que se pudo
rastrear es de 2014 y el esquema vigente no está en línea, así que está pedido
por carta al SEDES La Paz. Las fuentes y su estado de verificación están en
[`FUENTES.md`](FUENTES.md).

`test/reglas_clinicas_test.dart` cubre cada regla con un caso que la dispara y
otro que no, más la comprobación de que un bloqueo no guarda el registro ni
descuenta inventario.

## Validación de los formularios

`editorDialog` recibe el validador de cada campo. Antes lo adivinaba comparando
el texto de la etiqueta contra `'Correo'`, `'Cantidad'` y `'Contraseña'`, así
que cualquier otro campo —nombre de centro, teléfono, lote— entraba solo con
«no vacío».

| Campo | Qué exige ahora |
|---|---|
| Nombre de usuario | Nombre y apellido, cada parte de 2 letras o más |
| Correo | Formato y que no esté ya registrado |
| Nombre de centro | 4 caracteres y **que no exista otro con el mismo nombre** |
| Dirección | 6 caracteres |
| Teléfono de centro | Obligatorio y con formato (en el paciente sigue siendo opcional) |
| Lote de entrada | Que exista, que no esté retirado y que no esté vencido |
| Cantidad | Entero positivo con tope de 100.000 |

El nombre de centro duplicado era un fallo de datos, no de forma: el nombre es
la clave con la que se buscan lotes, turnos y campañas (`stock.center ==
center.name`), así que dos centros homónimos mezclaban su inventario.

Los controles de duplicado se hacen dentro del diálogo, no después de cerrarlo:
antes el aviso llegaba cuando el formulario ya se había cerrado y lo escrito se
había perdido.

### Lo que el campo no deja escribir

La validación no espera a «Guardar». Los siete formularios usan
`autovalidateMode: onUserInteraction`, así que el campo se marca en rojo en
cuanto se toca, y además cada uno limita lo que se puede teclear
(`Formatos`, en `widgets/form_fields.dart`):

| Campo | Solo admite | Máximo | Teclado |
|---|---|---|---|
| Nombre de persona | Letras, tildes y ñ; ni cifras ni símbolos | 40–60 | Texto, con mayúscula inicial |
| Nombre de centro, dirección | Texto con cifras; sin símbolos raros | 60–120 | Texto, con mayúscula inicial |
| Documento | Letras, cifras, espacio y guion | 25 | Texto en mayúsculas |
| Teléfono | Cifras, espacio, `+` y `-` | 20 | Numérico de teléfono |
| Lote | Letras, cifras y guion | 20 | Texto en mayúsculas |
| Cantidad, meta, días del esquema | Solo cifras | 5–6 | Numérico |
| Descripción, observaciones | Libre, con contador a la vista | 200 | Texto |

El contador «12/200» se muestra solo en los campos largos; en los cortos
ocuparía una línea bajo cada campo sin aportar nada.

### Editar y dar de baja

Centros y pacientes se editan desde su propia tarjeta, en el menú de los tres
puntos. **No se borra nada:** la baja es lógica, porque una dosis aplicada no
se puede quitar de un expediente y un centro con inventario y turnos pasados
tiene que seguir existiendo para que esos datos signifiquen algo.

| Entidad | Alta | Edición | Baja |
|---|---|---|---|
| Centro | Sí | Sí (Administrador) | Lógica, con condiciones |
| Paciente | Sí | Sí | Lógica, con condiciones |
| Usuario | Sí | Sí | Lógica (activar/desactivar) |
| Campaña | Sí | Sí, desde el detalle | Pendiente |

Qué cambia al dar de baja:

- **Centro**: deja de ofrecerse al crear campañas y desaparece del mapa
  ciudadano. Su inventario, sus turnos pasados y sus dosis siguen intactos.
  No se puede dar de baja si tiene turnos por atender o campañas sin
  finalizar, y el aviso dice cuántos son.
- **Paciente**: deja de aparecer al buscar a quién vacunar y sale del recuento
  de personas en atención. Su historial se conserva entero. No se puede dar de
  baja si tiene un turno por atender.

Renombrar un centro arrastra las referencias de lotes, campañas y dosis: el
nombre es la clave con la que se encuentran, así que cambiarlo sin más dejaría
el inventario huérfano.

### Lo que sigue faltando en el CRUD

- **Las campañas no se dan de baja.** Una campaña cancelada hoy solo se puede
  dejar vencer por fecha.
- **Un usuario creado no puede entrar**: `LocalAuthService` tiene las
  credenciales fijas de la maqueta, así que el alta no crea acceso.
- **El rol queda fijo en «Personal de salud»** al crear, de modo que
  «Coordinador» no se puede asignar desde la interfaz.

## Cuando algo falla

Una acción que falla nunca deja la pantalla muda. `intentar()`
(`app/lib/widgets/common.dart`) ejecuta la acción, traduce el fallo y devuelve
si salió bien; las pantallas solo navegan o cierran si devolvió `true`.

| Qué falló | Qué se muestra |
|---|---|
| Regla de negocio (`StateError`) | El mensaje de la regla, tal cual |
| Autenticación (`AuthException`) | El mensaje del servicio |
| Dato inválido (`ArgumentError`) | El motivo |
| Cualquier otra cosa: red, almacenamiento, plataforma | Un texto propio de cada acción, sin detalle técnico |

Está centralizado a propósito: repartir `try`/`catch` por veinte pantallas
termina en que unas avisan y otras se quedan calladas, que es el peor resultado
para quien está atendiendo y no sabe si el registro se guardó. Cubre el
registro de dosis y de pacientes, campañas, centros, inventario (entrada y
retiro de lote), turnos, exportación de CSV y PDF, copiado al portapapeles y
cierre de sesión. El inicio de sesión mantiene su propio manejo porque muestra
el error dentro del formulario, no como aviso flotante.

Mientras una acción está en curso, `ActionButton` se deshabilita, así que un
segundo toque no repite el guardado.

## Capturas y comprobaciones

`capturas/` incluye 22 PNG: las 15 pantallas, el menú Más, un formulario con errores, el modo oscuro, el análisis predictivo, el esquema de vacunación, una regla clínica bloqueando un registro y la validación en vivo de un diálogo. No incluyen la vista ciudadana ni el mapa: el motor de pruebas no tiene internet para cargar los mosaicos. Son renders del código Flutter ejecutado con el motor de pruebas de widgets, no imágenes copiadas del PDF ni capturas de un emulador Android. Las alturas varían para mostrar los formularios completos.

```bash
cd app
flutter analyze
flutter test
flutter build web
```

Al 30/11/2026 se verificaron 115 pruebas: 93 funcionales (`app_test.dart`, `dual_experience_test.dart`, `predictive_analysis_test.dart`, `reglas_clinicas_test.dart`, `errores_test.dart`, `validacion_crud_test.dart`, `baja_logica_test.dart` y `reporte_pdf_test.dart`) y 22 de capturas. Cubren la presentación de las rutas con un ancho móvil de 390 px, credenciales, navegación, búsqueda, documento duplicado, inventario, la vista ciudadana sin internet, el alta de un centro con ubicación, la ruta de «Cómo llegar», la separación entre la vista del ciudadano y la del personal, el acceso por rol al análisis predictivo, las reglas clínicas del registro de dosis, la validación de los formularios de alta y edición, y el aviso en pantalla cuando una acción falla. El analizador terminó sin incidencias y la compilación web pasó. `test/screenshots_test.dart` regenera las capturas; necesita `FLUTTER_ROOT` apuntando al SDK para cargar la fuente de iconos en el motor de pruebas.

## Alcance y fidelidad visual

Se conservan la paleta verde y blanca, los textos principales, las tarjetas, las secciones y las ilustraciones de equipo médico y vacuna extraídas del PDF suministrado. Las interfaces se construyen con widgets Material editables, no como una imagen de pantalla con zonas pulsables.

La entrega es una adaptación funcional; **no es una réplica idéntica píxel por píxel**. Los iconos Material, tipografía, tamaños, espaciado y adaptación al ancho tienen diferencias respecto a los mockups rasterizados. Los formularios de creación empiezan vacíos. El botón de historial «Ver comprobante» muestra el texto en un diálogo; «Compartir» lo copia al portapapeles. No se implementó descarga de un comprobante como archivo.

Los números del análisis predictivo son simulados y no provienen de ningún modelo entrenado (ver la sección correspondiente). Los datos de la app son ficticios y duran hasta recargar/cerrar la aplicación: la base local de `supabase/` está lista, pero la app todavía no se conecta a ella. No hay recuperación de contraseña por correo, cambio de contraseña real ni geolocalización del usuario. El mapa necesita internet la primera vez que se abre cada zona. Los reportes iniciales reproducen las cifras de la referencia; al filtrar consultan solamente los registros disponibles en memoria. Los enlaces de soporte, privacidad e idioma abren información local.

El proyecto Next.js del adjunto no se utiliza: esta entrega implementa las interfaces Flutter solicitadas sin depender de un servidor. La fuente Roboto conserva su licencia en `app/assets/fonts/Roboto_LICENSE.txt`.
