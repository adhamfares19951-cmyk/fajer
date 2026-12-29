import 'package:flutter/material.dart';

import 'app.dart';
import 'core/config.dart';
import 'core/insecure_config_app.dart';
import 'core/telemetry/crash_reporter.dart';
import 'core/theme/app_theme.dart';
import 'features/city/view/building_sprite.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppTheme.registerFontLicenses();
  CrashReporter.install();

  if (!AppConfig.isApiBaseUrlAllowed()) {
    runApp(const InsecureApiConfigApp(configuredUrl: AppConfig.apiBaseUrl));
    return;
  }

  await BuildingSprite.loadAvailableArt();
  runApp(const FajrApp());
}
