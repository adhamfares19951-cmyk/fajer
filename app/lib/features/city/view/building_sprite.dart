import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'building_art.dart';

/// A building picture: the PNG in `assets/buildings/<type>.png` when it exists,
/// otherwise the code-drawn placeholder ([BuildingPainter]).
/// Dropping a new PNG in that folder is enough to change the look of the city.
class BuildingSprite extends StatelessWidget {
  const BuildingSprite(
      {super.key,
      required this.type,
      this.faded = false,
      this.scaffold = false});

  final String type;

  /// Locked or not built yet.
  final bool faded;

  /// First construction still running.
  final bool scaffold;

  static Set<String> _available = const {};
  static bool _hasGround = false;

  /// True when `assets/city/ground.png` (the painted city ground) is in the app.
  static bool get hasGround => _hasGround;

  /// Reads the asset list once at start-up (see main.dart).
  static Future<void> loadAvailableArt() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final assets = manifest.listAssets();
      _hasGround = assets.contains('assets/city/ground.png');
      _available = assets
          .where((path) =>
              path.startsWith('assets/buildings/') && path.endsWith('.png'))
          .map((path) =>
              path.substring('assets/buildings/'.length, path.length - 4))
          .toSet();
    } catch (_) {
      _available = const {};
    }
  }

  static bool hasArt(String type) => _available.contains(type);

  @override
  Widget build(BuildContext context) {
    if (!hasArt(type)) {
      return CustomPaint(
          painter:
              BuildingPainter(type: type, faded: faded, scaffold: scaffold));
    }

    Widget image = Image.asset(
      'assets/buildings/$type.png',
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
      filterQuality: FilterQuality.medium,
    );

    if (faded) {
      image = Opacity(
        opacity: .45,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix([
            0.33,
            0.33,
            0.33,
            0,
            0,
            0.33,
            0.33,
            0.33,
            0,
            0,
            0.33,
            0.33,
            0.33,
            0,
            0,
            0,
            0,
            0,
            1,
            0,
          ]),
          child: image,
        ),
      );
    } else if (scaffold) {
      image = Stack(
        fit: StackFit.expand,
        children: [
          Opacity(opacity: .55, child: image),
          const CustomPaint(painter: ScaffoldingPainter()),
        ],
      );
    }

    return image;
  }
}
