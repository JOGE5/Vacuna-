import 'package:flutter/material.dart';
import 'app.dart';
import 'core/supabase_config.dart';
import 'core/supabase_app_store.dart';
import 'core/app_store.dart';
import 'core/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const demo = bool.fromEnvironment('VACUNAPLUS_DEMO');
  if (demo) {
    runApp(VacunaPlusApp(store: AppStore(auth: RegionalDemoAuthService())));
    return;
  }
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (url.isEmpty || key.isEmpty || url == 'https://eupodocpqoedinvpdgxk.supabase.co') {
    runApp(const MaterialApp(home: Scaffold(body: Center(child: Text(
      'Rama regional: configura un Supabase local/staging explícito. Para la vista previa usa VACUNAPLUS_DEMO=true.',
      textAlign: TextAlign.center,
    )))));
    return;
  }
  await VacunaSupabase.initialize();
  runApp(VacunaPlusApp(store: SupabaseAppStore()));
}
