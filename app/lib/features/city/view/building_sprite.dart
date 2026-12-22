import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'building_art.dart';

/// A building picture: `.webp` in `assets/buildings/<type>.webp` when it exists,
/// otherwise the code-drawn placeholder ([BuildingPainter]).
/// Building images are cropped to their base bounds: width = slot width, bottom = slot bottom.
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

  /// True when `assets/city/ground.webp` is in the app.
  static bool get hasGround => _hasGround;

  /// Path to the bundled city ground asset (`assets/city/ground.webp`).
  static String? get groundAsset =>
      _hasGround ? 'assets/city/ground.webp' : null;

  /// Reads the asset list once at start-up (see main.dart).
  static Future<void> loadAvailableArt() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final assets = manifest.listAssets();
      _hasGround = assets.contains('assets/city/ground.webp');
      _available = assets
          .where((path) =>
              path.startsWith('assets/buildings/') && path.endsWith('.webp'))
          .map((path) =>
              path.substring('assets/buildings/'.length, path.length - 5))
          .toSet();
    } catch (_) {
      _available = const {};
      _hasGround = false;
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
      'assets/buildings/$type.webp',
      fit: BoxFit.fitWidth,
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
