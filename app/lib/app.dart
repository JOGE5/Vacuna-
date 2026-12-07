import 'package:flutter/material.dart';
import 'citizen/citizen_controller.dart';
import 'citizen/citizen_repository.dart';
import 'citizen/demo_citizen_repository.dart';
import 'citizen/screens/citizen_shell.dart';
import 'core/app_store.dart';
import 'core/supabase_app_store.dart';
import 'core/supabase_config.dart';
import 'core/theme.dart';
import 'design_system/theme.dart';
import 'screens/design_system_gallery_screen.dart';
import 'screens/login_screen.dart';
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
  late String? _session = _sessionId;

  String? get _sessionId => !store.signedIn
      ? null
      : store.isGuest
      ? 'invitado'
      : store.currentUser.id;

  @override
  void initState() {
    super.initState();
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

  Widget _staff(Widget screen) {
    if (!store.signedIn) {
      return store is SupabaseAppStore ? const LoginScreen() : screen;
    }
    if (store.isGuest || store.currentUser.role == AppStore.citizenRole) {
      return const CitizenShell();
    }
    return screen;
  }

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
        routes: {
          '/': (c) => const LoginScreen(),
          '/home': (c) => _staff(const DashboardScreen()),
          '/campaigns': (c) => _staff(const CampaignListScreen()),
          '/campaign/new': (c) => _staff(const CreateCampaignScreen()),
          '/campaign/detail': (c) => _staff(
            store.selectedCampaign == null
                ? const CampaignListScreen()
                : const CampaignDetailScreen(),
          ),
          '/campaign/edit': (c) => _staff(const EditCampaignScreen()),
          '/patient/new': (c) => _staff(const PatientRegistrationScreen()),
          '/patients': (c) => _staff(const PatientListScreen()),
          '/vaccination': (c) => _staff(const VaccinationRegistrationScreen()),
          '/history': (c) => _staff(
            store.selectedPatient == null
                ? const PatientListScreen()
                : const VaccinationHistoryScreen(),
          ),
          '/inventory': (c) => _staff(const InventoryScreen()),
          '/centers': (c) => _staff(const CentersScreen()),
          '/reports': (c) => _staff(const ReportsScreen()),
          '/predictive-analysis': (c) => _staff(
            store.canViewPredictiveAnalysis
                ? const VpKeepLight(child: PredictiveAnalysisScreen())
                : const MoreScreen(),
          ),
          '/users': (c) =>
              _staff(store.isAdmin ? const UsersScreen() : const MoreScreen()),
          '/esquema': (c) => _staff(
            store.isAdmin ? const ScheduleScreen() : const MoreScreen(),
          ),
          '/profile': (c) => _staff(const ProfileScreen()),
          '/more': (c) => _staff(const MoreScreen()),
          '/explorar': (c) => const CitizenShell(),
          '/turnos': (c) => _staff(const AppointmentsScreen()),
          '/turnos/atrasados': (c) =>
              store.signedIn &&
                  !store.isGuest &&
                  store.currentUser.role != AppStore.citizenRole
              ? const AppointmentsScreen(showOverdue: true)
              : const LoginScreen(),
          '/mi-turno': (c) => const CitizenShell(initialTab: 2),
          '/design-system': (c) => const DesignSystemGalleryScreen(),
        },
      ),
    ),
  );
}
