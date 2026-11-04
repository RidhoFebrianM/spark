import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/phone_frame.dart';
import 'core/env.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!Env.isConfigured) {
    runApp(const MissingConfigApp());
    return;
  }
  await initializeDateFormatting('id');
  await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabaseKey);
  // No automatic retries: failures surface immediately with a "Coba lagi" action.
  const app = SparkApp();
  runApp(
    ProviderScope(
      retry: (_, _) => null,
      // Phone frame is a local dev preview only; staging/production web builds render full-screen.
      child: kIsWeb && Env.appEnv == 'development' ? const PhoneFrame(child: app) : app,
    ),
  );
}
