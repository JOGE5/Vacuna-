import 'package:flutter/material.dart';
import 'citizen/citizen_controller.dart';
import 'citizen/citizen_repository.dart';
import 'citizen/demo_citizen_repository.dart';
import 'citizen/screens/citizen_shell.dart';
import 'core/app_store.dart';
import 'core/supabase_app_store.dart';
import 'core/supabase_config.dart';
import 'core/theme.dart';
import 'screens/design_system_gallery_screen.dart';
import 'screens/login_screen.dart';
import 'screens/regional_screen.dart';
import 'screens/operational_vaccination_screen.dart';
import 'screens/operational_logistics_screen.dart';
import 'screens/operational_agenda_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/campaign_list_screen.dart';
import 'screens/create_campaign_screen.dart';
import 'screens/campaign_detail_screen.dart';
import 'screens/edit_campaign_screen.dart';
import 'screens/patient_registration_screen.dart';
import 'screens/patient_list_screen.dart';
import 'screens/vaccination_registration_screen.dart';
import 'screens/vaccination_history_screen.dart';
import 'screens/inventory_screen.dart';
import 'screens/centers_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/schedule_screen.dart';
import 'screens/users_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/more_screen.dart';
import 'screens/appointments_screen.dart';
import 'screens/predictive_analysis_screen.dart';

class VacunaPlusApp extends StatefulWidget {
  /// Sin valor, la ruta inicial sale de la URL del navegador, así que los
  /// enlaces directos (`#/inventory`) abren su pantalla.
  const VacunaPlusApp({super.key, this.initialRoute, this.store, this.citizen});
  final String? initialRoute;
  final AppStore? store;
  final CitizenController? citizen;
  @override
  State<VacunaPlusApp> createState() => _VacunaPlusAppState();
}

class _VacunaPlusAppState extends State<VacunaPlusApp> {
  late final AppStore store = widget.store ?? AppStore();
  static final _light = appTheme(), _dark = appDarkTheme();
  late bool _darkMode = store.darkMode;
  late final CitizenController citizen =
      widget.citizen ??
      CitizenController(
        store is SupabaseAppStore
            ? SupabaseCitizenRepository.client(VacunaSupabase.client)
            : DemoCitizenRepository(store),
        now: store.now,
      );
  String? _session;

  String? get _sessionId => !store.signedIn
      ? null
      : store.isGuest
      ? 'invitado'
      : store.currentUser.id;

  @override
  void initState() {
    super.initState();
    _session = _sessionId;
    store.addListener(_syncTheme);
  }

  void _syncTheme() {
    if (_sessionId != _session) {
      _session = _sessionId;
      citizen.clearAppointments();
    }
    if (store.darkMode != _darkMode) {
      setState(() => _darkMode = store.darkMode);
    }
  }

  @override
  void dispose() {
    store.removeListener(_syncTheme);
    if (widget.citizen == null) citizen.dispose();
    if (widget.store == null) store.dispose();
    super.dispose();
  }

  bool get _localPilot =>
      const bool.fromEnvironment('VACUNAPLUS_OPERATIONS_PILOT') &&
      const [
        'localhost',
        '127.0.0.1',
        '10.0.2.2',
      ].contains(Uri.tryParse(VacunaSupabase.url)?.host);

  @override
  Widget build(BuildContext context) => StoreScope(
    store: store,
    child: CitizenScope(
      controller: citizen,
      child: MaterialApp(
        title: 'VacunaPlus',
        debugShowCheckedModeBanner: false,
        theme: _light,
        darkTheme: _dark,
        themeMode: _darkMode ? ThemeMode.dark : ThemeMode.light,
        initialRoute: widget.initialRoute,
        onUnknownRoute: (_) =>
            MaterialPageRoute<void>(builder: (c) => const LoginScreen()),
        routes: _guardedRoutes({
          '/': (c) => const LoginScreen(),
          '/home': (c) =>
              store is SupabaseAppStore ||
                  (const bool.fromEnvironment('VACUNAPLUS_DEMO') &&
                      store.isAdmin)
              ? const RegionalScreen()
              : const DashboardScreen(),
          '/design-system': (c) => const DesignSystemGalleryScreen(),
          '/agenda': (c) => OperationalAgendaScreen(
            verifyMfa: (context) =>
                verifyRegionalTotp(context, VacunaSupabase.client),
            rpc: (name, params) async =>
                await VacunaSupabase.client.rpc(name, params: params),
          ),
          '/regional': (c) => const RegionalScreen(),
          '/campaigns': (c) => const CampaignListScreen(),
          '/campaign/new': (c) => const CreateCampaignScreen(),
          '/campaign/detail': (c) => store.selectedCampaign == null
              ? const CampaignListScreen()
              : const CampaignDetailScreen(),
          '/campaign/edit': (c) => const EditCampaignScreen(),
          '/patient/new': (c) => const PatientRegistrationScreen(),
          '/patients': (c) => const PatientListScreen(),
          '/vaccination': (c) {
            if (store is! SupabaseAppStore) {
              return const VaccinationRegistrationScreen();
            }
            final host = Uri.tryParse(VacunaSupabase.url)?.host;
            const pilot = bool.fromEnvironment('VACUNAPLUS_OPERATIONS_PILOT');
            final local = const [
              'localhost',
              '127.0.0.1',
              '10.0.2.2',
            ].contains(host);
            if (pilot &&
                local &&
                store.signedIn &&
                !store.isGuest &&
                store.currentUser.active &&
                const [
                  'Responsable de sede',
                  'Personal de salud',
                ].contains(store.currentUser.role)) {
              return OperationalVaccinationScreen(
                key: ValueKey(store.currentUser.id),
                rpc: (name, params) async =>
                    await VacunaSupabase.client.rpc(name, params: params),
              );
            }
            return Scaffold(
              appBar: AppBar(title: const Text('Registrar vacunación')),
              body: const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Registro conectado aún no autorizado. '
                  'El piloto solo está disponible en una base local de pruebas.',
                ),
              ),
            );
          },
          '/history': (c) => store.selectedPatient == null
              ? const PatientListScreen()
              : const VaccinationHistoryScreen(),
          '/inventory': (c) {
            if (store is! SupabaseAppStore) return const InventoryScreen();
            final host = Uri.tryParse(VacunaSupabase.url)?.host;
            const pilot = bool.fromEnvironment('VACUNAPLUS_OPERATIONS_PILOT');
            if (pilot &&
                const ['localhost', '127.0.0.1', '10.0.2.2'].contains(host) &&
                store.signedIn &&
                !store.isGuest &&
                store.currentUser.active &&
                const [
                  'Responsable de sede',
                  'Personal de salud',
                ].contains(store.currentUser.role)) {
              return OperationalLogisticsScreen(
                key: ValueKey(store.currentUser.id),
                isAdmin: false,
                verifyMfa: () => verifyRegionalTotp(c, VacunaSupabase.client),
                rpc: (name, params) async =>
                    await VacunaSupabase.client.rpc(name, params: params),
              );
            }
            return Scaffold(
              appBar: AppBar(title: const Text('Inventario')),
              body: const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Inventario conectado aún no autorizado. El piloto solo '
                  'está disponible en una base local de pruebas.',
                ),
              ),
            );
          },
          '/centers': (c) => const CentersScreen(),
          '/reports': (c) => const ReportsScreen(),
          '/predictive-analysis': (c) => store.canViewPredictiveAnalysis
              ? const PredictiveAnalysisScreen()
              : const MoreScreen(),
          '/users': (c) =>
              store.isAdmin ? const UsersScreen() : const MoreScreen(),
          '/esquema': (c) =>
              store.isAdmin ? const ScheduleScreen() : const MoreScreen(),
          '/profile': (c) => const ProfileScreen(),
          '/more': (c) => const MoreScreen(),
          '/explorar': (c) => const CitizenShell(),
          '/turnos': (c) => const AppointmentsScreen(),
          '/turnos/atrasados': (c) =>
              store.signedIn &&
                  !store.isGuest &&
                  store.currentUser.role != AppStore.citizenRole
              ? const AppointmentsScreen(showOverdue: true)
              : const LoginScreen(),
          '/mi-turno': (c) => const CitizenShell(initialTab: 2),
        }),
      ),
    ),
  );

  Map<String, WidgetBuilder> _guardedRoutes(
    Map<String, WidgetBuilder> routes,
  ) => routes.map(
    (path, builder) => MapEntry(path, (context) {
      final s = StoreScope.of(context);
      if (path == '/' || path == '/design-system') return builder(context);
      final publicCitizen = path == '/explorar' || path == '/mi-turno';
      if (s is! SupabaseAppStore) {
        if (!publicCitizen &&
            path != '/turnos/atrasados' &&
            (s.isGuest ||
                (s.signedIn && s.currentUser.role == AppStore.citizenRole))) {
          return const CitizenShell();
        }
        if (const bool.fromEnvironment('VACUNAPLUS_DEMO')) {
          final public = publicCitizen || path == '/turnos';
          if (!public &&
              (!s.signedIn ||
                  !s.currentUser.active ||
                  s.isGuest ||
                  s.currentUser.role == AppStore.citizenRole))
            return const LoginScreen();
        }
        return builder(context);
      }
      if (s.credentialSetup) return const LoginScreen();
      if (publicCitizen) return builder(context);
      if (s.restoring)
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      if (!s.signedIn || !s.currentUser.active || s.isGuest) {
        return const LoginScreen();
      }
      if (s.currentUser.role == AppStore.citizenRole) {
        return path == '/home'
            ? const CitizenShell()
            : const Scaffold(
                body: Center(
                  child: Text('Esta ruta requiere una cuenta de personal.'),
                ),
              );
      }
      final regional = [
        'Administrador',
        'Coordinador',
        'Responsable de sede',
      ].contains(s.currentUser.role);
      if (regional && (path == '/home' || path == '/regional')) {
        return const RegionalScreen();
      }
      final clinical = const [
        'Responsable de sede',
        'Personal de salud',
      ].contains(s.currentUser.role);
      if (clinical && path == '/agenda' && _localPilot) return builder(context);
      if (clinical && (path == '/vaccination' || path == '/inventory')) {
        return builder(context);
      }
      if (path == '/predictive-analysis' && s.canViewPredictiveAnalysis) {
        return builder(context);
      }
      if (clinical && path == '/home') {
        return Scaffold(
          appBar: AppBar(title: const Text('Operación sanitaria')),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Piloto conectado local con datos sintéticos.'),
                TextButton(
                  onPressed: () => Navigator.pushNamed(context, '/vaccination'),
                  child: const Text('Registrar vacunación'),
                ),
                TextButton(
                  onPressed: () => Navigator.pushNamed(context, '/agenda'),
                  child: const Text('Agenda y llegadas'),
                ),
                TextButton(
                  onPressed: () => Navigator.pushNamed(context, '/inventory'),
                  child: const Text('Inventario de sede'),
                ),
                TextButton(
                  onPressed: () async {
                    await s.signOut();
                    if (context.mounted)
                      Navigator.pushNamedAndRemoveUntil(
                        context,
                        '/',
                        (_) => false,
                      );
                  },
                  child: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ),
        );
      }
      // Las pantallas heredadas leen/escriben fixtures locales; no presentarlas
      // como operaciones reales mientras no exista un contrato de backend.
      return Scaffold(
        appBar: AppBar(title: const Text('Acceso restringido')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Ruta no autorizada o pendiente de integración segura.',
              ),
              TextButton(
                onPressed: () async {
                  await s.signOut();
                  if (context.mounted)
                    Navigator.pushNamedAndRemoveUntil(
                      context,
                      '/',
                      (_) => false,
                    );
                },
                child: const Text('Cerrar sesión'),
              ),
            ],
          ),
        ),
      );
    }),
  );
}
