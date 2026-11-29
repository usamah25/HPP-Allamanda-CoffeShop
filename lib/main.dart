import 'package:allamanda_hpp/app.dart';
import 'package:allamanda_hpp/core/config/app_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final config = AppConfig.fromEnvironment();
  try {
    config.validate();
  } on AppConfigurationException catch (error) {
    runApp(ConfigurationErrorApp(message: error.message));
    return;
  }

  await Supabase.initialize(
    url: config.supabaseUrl.trim(),
    publishableKey: config.supabaseAnonKey.trim(),
  );

  runApp(const ProviderScope(child: AllamandaApp()));
}
