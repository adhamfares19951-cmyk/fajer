import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'building_art.dart';

/// A building picture: `.webp` (preferred) or `.png` in `assets/buildings/<type>.*`
/// when it exists, otherwise the code-drawn placeholder ([BuildingPainter]).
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

  static Map<String, String> _available = const {};
  static String? _groundAsset;

  /// True when `assets/city/ground.webp` or `assets/city/ground.png` is in the app.
  static bool get hasGround => _groundAsset != null;

  /// Path to the bundled city ground asset (prefers `.webp` over `.png`).
  static String? get groundAsset => _groundAsset;

  /// Reads the asset list once at start-up (see main.dart).
  static Future<void> loadAvailableArt() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final assets = manifest.listAssets();
      if (assets.contains('assets/city/ground.webp')) {
        _groundAsset = 'assets/city/ground.webp';
      } else if (assets.contains('assets/city/ground.png')) {
        _groundAsset = 'assets/city/ground.png';
      } else {
        _groundAsset = null;
      }

      final map = <String, String>{};
      for (final path in assets) {
        if (!path.startsWith('assets/buildings/')) continue;
        if (path.endsWith('.png')) {
          final key =
              path.substring('assets/buildings/'.length, path.length - 4);
          map.putIfAbsent(key, () => path);
        } else if (path.endsWith('.webp')) {
          final key =
              path.substring('assets/buildings/'.length, path.length - 5);
          map[key] = path; // .webp overrides .png when both exist
        }
      }
      _available = map;
    } catch (_) {
      _available = const {};
      _groundAsset = null;
    }
  }

  static bool hasArt(String type) => _available.containsKey(type);

  @override
  Widget build(BuildContext context) {
    final assetPath = _available[type];
    if (assetPath == null) {
      return CustomPaint(
          painter:
              BuildingPainter(type: type, faded: faded, scaffold: scaffold));
    }

    Widget image = Image.asset(
      assetPath,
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
