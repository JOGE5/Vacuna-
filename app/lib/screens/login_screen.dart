import 'package:flutter/material.dart';
import '../core/app_store.dart';
import '../core/auth_service.dart';
import '../core/supabase_auth_service.dart';
import '../core/supabase_app_store.dart';
import '../core/supabase_config.dart';
import '../design_system/design_system.dart';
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
      if (ModalRoute.of(context)?.isCurrent != true || !store.signedIn || store.isGuest) {
        _redirecting = false;
        return;
      }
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
    if (s is SupabaseAppStore && s.credentialSetup) {
      return Scaffold(body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:420),child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Text('Establecer nueva contraseña'),TextField(controller:password,obscureText:true,decoration:const InputDecoration(labelText:'Nueva contraseña (mínimo 12 caracteres)')),if(error!=null)Text(error!),FilledButton(onPressed:loading?null:()async{if(password.text.length<12){setState(()=>error='Utiliza al menos 12 caracteres.');return;}setState(()=>loading=true);try{await s.completeCredential(password.text);password.clear();if(mounted)setState(()=>error='Credencial actualizada. Inicia sesión nuevamente.');}catch(_){if(mounted)setState(()=>error='No se pudo completar la credencial. Solicita un enlace vigente.');}finally{if(mounted)setState(()=>loading=false);}},child:const Text('Guardar contraseña')),TextButton(onPressed:()=>s.signOut(),child:const Text('Cancelar'))])))));
    }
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
                      onPressed: () async {
                        if (s is! SupabaseAppStore) { toast(context,'Las cuentas demo conservan sus credenciales de prueba.'); return; }
                        if(Validators.email(email.text)!=null){toast(context,'Escribe tu correo electrónico.');return;}
                        try { await VacunaSupabase.client.auth.resetPasswordForEmail(email.text.trim(),redirectTo:Uri.base.origin); } catch (_) { /* No enumerar cuentas. */ }
                        if(context.mounted)toast(context,'Si la cuenta existe, recibirás instrucciones de recuperación.');
                      },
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
