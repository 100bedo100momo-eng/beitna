import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/config.dart';
import 'app/database_holder.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // القاعدة المحلية تُفتح قبل أي شاشة: كل كتابة تحدث على النسخة نفسها.
  await DatabaseHolder.open();

  if (AppConfig.hasSupabase) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabaseAnonKey,
    );
  }

  runApp(const ProviderScope(child: BaytnaApp()));
}
