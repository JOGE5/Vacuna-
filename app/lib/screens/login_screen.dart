import 'package:flutter/material.dart';
import '../core/app_store.dart';
import '../core/auth_service.dart';
import '../core/supabase_auth_service.dart';
import '../design_system/tokens.dart';
import '../core/validators.dart';
import '../widgets/common.dart';
import '../widgets/page_shell.dart';
import '../widgets/form_fields.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController(), password = TextEditingController();
  final emailFocus = FocusNode();
  bool hidden = true, loading = false;
  String? error;
  AppStore? _observedStore;
  bool _redirecting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = StoreScope.of(context);
    if (identical(_observedStore, store)) return;
    _observedStore?.removeListener(_onAuthChanged);
    _observedStore = store;
    if (store.auth is SupabaseAuthService) {
      store.addListener(_onAuthChanged);
      _onAuthChanged();
    }
  }

  void _onAuthChanged() {
    final store = _observedStore;
    if (!mounted || store == null || !store.signedIn || _redirecting) return;
    if (store.isGuest) return;
    _redirecting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = store.currentUser.role == AppStore.citizenRole
          ? '/explorar'
          : '/home';
      Navigator.pushNamedAndRemoveUntil(context, route, (_) => false);
    });
  }

  @override
  void dispose() {
    _observedStore?.removeListener(_onAuthChanged);
    email.dispose();
    password.dispose();
    emailFocus.dispose();
    super.dispose();
  }

  Future<void> _submit(AppStore s) async {
    if (loading || !form.currentState!.validate()) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await s.signIn(email.text, password.text);
      if (!mounted) return;
      if (s.auth is! SupabaseAuthService) {
        Navigator.pushNamedAndRemoveUntil(context, '/home', (r) => false);
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      // Un fallo de red o del servidor no es AuthException y antes se perdía.
      if (mounted) {
        setState(
          () => error =
              'No se pudo conectar. Revisa tu conexión e inténtalo '
              'de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _openCitizenView() =>
      Navigator.pushNamedAndRemoveUntil(context, '/explorar', (r) => false);

  Future<void> _google(AppStore s) async {
    try {
      await s.signInWithGoogle();
      // Supabase OAuth vuelve por redirect; AppStore detecta la sesión.
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'No se pudo iniciar sesión con Google.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    return PageShell(
      child: Column(
        children: [
          const Brand(large: true),
          const SizedBox(height: 14),
          const ThemeIllustration(
            'assets/images/equipo_medico.png',
            height: 140,
          ),
          const Text(
            'Cuidamos juntos',
            style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
          ),
          gap,
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Elige cómo quieres entrar',
              style: TextStyle(
                color: context.vp.text,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          gap,
          Row(
            children: [
              Expanded(
                child: _AccessCard(
                  icon: Icons.badge_outlined,
                  title: 'Personal de salud',
                  detail: 'Gestión y campañas',
                  onTap: () => emailFocus.requestFocus(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _AccessCard(
                  icon: Icons.explore_outlined,
                  title: 'Ciudadanía',
                  detail: 'Centros y turnos',
                  onTap: () {
                    s.enterAsGuest();
                    _openCitizenView();
                  },
                ),
              ),
            ],
          ),
          const Align(
            alignment: Alignment.centerLeft,
            child: SectionTitle('Acceso del personal', Icons.lock_outline),
          ),
          Panel(
            padding: 20,
            child: Form(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InputField(
                    'Correo electrónico',
                    email,
                    focusNode: emailFocus,
                    validator: Validators.email,
                    icon: Icons.mail_outline,
                    keyboard: TextInputType.emailAddress,
                  ),
                  const Text(
                    'Contraseña',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 5),
                  TextFormField(
                    controller: password,
                    obscureText: hidden,
                    validator: Validators.password,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: hidden
                            ? 'Mostrar contraseña'
                            : 'Ocultar contraseña',
                        onPressed: () => setState(() => hidden = !hidden),
                        icon: Icon(
                          hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('Recuperar contraseña'),
                          content: const Text(
                            'Esta es una demostración local. Introduce un correo válido; el envío de recuperación requiere conectar un servicio de autenticación.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c),
                              child: const Text('Entendido'),
                            ),
                          ],
                        ),
                      ),
                      child: const Text('Olvidé mi contraseña'),
                    ),
                  ),
                  if (error != null) Notice(error!, warning: true),
                  ActionButton(
                    loading ? 'Ingresando…' : 'Ingresar',
                    () => _submit(s),
                    icon: Icons.login,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          const SectionTitle('Para la ciudadanía', Icons.location_on_outlined),
          gap,
          ActionButton(
            'Continuar con Google',
            () => _google(s),
            icon: Icons.account_circle_outlined,
            outlined: true,
          ),
          gap,
          ActionButton(
            'Entrar como invitado',
            () {
              s.enterAsGuest();
              _openCitizenView();
            },
            icon: Icons.explore_outlined,
            outlined: true,
          ),
        ],
      ),
    );
  }
}

class _AccessCard extends StatelessWidget {
  const _AccessCard({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Panel(
    padding: 8,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: SizedBox(
        height: 78,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: context.vp.brand, size: 25),
            const SizedBox(height: 4),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: TextStyle(
                color: context.vp.text,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              detail,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.vp.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    ),
  );
}
