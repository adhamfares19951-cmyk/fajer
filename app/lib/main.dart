import 'package:flutter/material.dart';

import 'app.dart';
import 'features/city/view/building_sprite.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BuildingSprite.loadAvailableArt();
  runApp(const FajrApp());
}
