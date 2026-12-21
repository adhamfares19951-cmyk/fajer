import 'package:flutter/material.dart';

import 'app.dart';
import 'core/telemetry/crash_reporter.dart';
import 'features/city/view/building_sprite.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  CrashReporter.install();
  await BuildingSprite.loadAvailableArt();
  runApp(const FajrApp());
}
