import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/entities.dart';
import 'app_store.dart';
import 'supabase_auth_service.dart';
import 'supabase_config.dart';

/// Estado de sesión real para producción. El AppStore de demostración se
/// mantiene intacto para las pruebas existentes y la rama principal.
class SupabaseAppStore extends AppStore {
  SupabaseAppStore() : super(auth: const SupabaseAuthService()) {
    _authSubscription = VacunaSupabase.client.auth.onAuthStateChange.listen((
      event,
    ) {
      if (event.event == AuthChangeEvent.signedOut) {
        ++_request;
        credentialSetup = false;
        recovering = false;
        restoring = false;
        _account = null;
        _guest = false;
        myAppointment = null;
        notifyListeners();
      } else if (event.session != null) {
        if (event.event == AuthChangeEvent.passwordRecovery) recovering = true;
        _restore();
      }
    }, onError: (Object error, StackTrace stack) {
      ++_request;
      restoring = false;
      _account = null;
      _guest = false;
      notifyListeners();
    });
    _restore();
  }

  StreamSubscription<AuthState>? _authSubscription;
  AppUser? _account;
  bool _guest = false;
  bool restoring = true;
  bool credentialSetup = false;
  bool recovering = false;
  Future<void> completeCredential(String password) async {
    if (!credentialSetup || VacunaSupabase.client.auth.currentSession == null) throw StateError("Sesión no válida");
    await VacunaSupabase.client.auth.updateUser(UserAttributes(password: password));
    if (!recovering) { await VacunaSupabase.client.rpc("regional_activar_invitacion"); }
    credentialSetup = false; recovering = false;
    await signOut();
  }
  int _request = 0;

  @override
  bool get signedIn => !credentialSetup && ((_account?.active == true && VacunaSupabase.client.auth.currentSession != null) || _guest);

  @override
  bool get isGuest => _guest;

  @override
  AppUser get currentUser =>
      _account ??
      (_guest
          ? AppUser('Invitado', '', AppStore.guestRole, true)
          : AppUser('Sin sesión', '', AppStore.guestRole, false));

  Future<void> _restore() async {
    final request = ++_request;
    restoring = true;
    _account = null;
    notifyListeners();
    try {
      if (VacunaSupabase.client.auth.currentSession != null) {
        final pending = await VacunaSupabase.client.rpc('regional_invitacion_pendiente') == true;
        if (request != _request) return;
        if (pending || recovering) { credentialSetup=true; _account=null; _guest=false; return; }
      }
      credentialSetup=false;
      final account = await (auth as SupabaseAuthService).currentUser();
      if (request != _request) return;
      if (account != null && !account.active) {
        await auth.signOut();
        return;
      }
      if (_account?.id != account?.id || _guest) myAppointment = null;
      _account = account;
      _guest = false;
      notifyListeners();
    } catch (e) {
      if (request == _request) _account = null;
      debugPrint('No se pudo verificar la sesión.');
    } finally {
      if (request == _request) {
        restoring = false;
        notifyListeners();
      }
    }
  }

  @override
  Future<void> signIn(String email, String password) async {
    final account = await auth.signIn(email, password);
    ++_request;
    restoring = false;
    _account = account;
    _guest = false;
    myAppointment = null;
    notifyListeners();
  }

  @override
  Future<void> signInWithGoogle() async {
    // OAuth redirige a Google. La sesión llega al volver mediante el listener.
    await auth.signInWithGoogle();
  }

  @override
  void enterAsGuest() {
    ++_request;
    restoring = false;
    _account = null;
    _guest = true;
    myAppointment = null;
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    ++_request;
    restoring = false;
    _account = null;
    _guest = false;
    notifyListeners();
    await auth.signOut();
    _account = null;
    _guest = false;
    myAppointment = null;
    notifyListeners();
  }

  /// No heredar el descuento en memoria cuando la sesión es real.
  /// El piloto RPC necesita datos persistidos y atención confirmada por ID.
  /// Hasta conectar ese recorrido, fallar explícitamente conserva la integridad.
  @override
  void addVaccination(Vaccination v, Stock stock, Campaign? c) {
    throw StateError(
      'La vacunación conectada todavía requiere validar el flujo operativo. '
      'No se guardó la dosis ni se descontó inventario.',
    );
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
