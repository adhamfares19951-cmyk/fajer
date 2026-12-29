import 'package:flutter/material.dart';

import '../art/game_art.dart';
import '../theme/app_theme.dart';
import 'game_asset_image.dart';

/// The Emir's picture. The art is a tall cut-out (3:4, head to knees), so a
/// small round avatar has to zoom on the face: use [EmirPortrait.face] there.
class EmirPortrait extends StatelessWidget {
  const EmirPortrait({super.key}) : _face = false;

  const EmirPortrait.face({super.key}) : _face = true;

  final bool _face;

  @override
  Widget build(BuildContext context) {
    const fallback = Center(
      child: Icon(Icons.person, color: AppTheme.ivory, size: 34),
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3A5570), Color(0xFF14202E)],
        ),
      ),
      child: _face
          ? LayoutBuilder(
              builder: (context, constraints) {
                // A square 330 px wide around the head, out of 768 x 1024.
                final width = constraints.maxWidth * 768 / 330;
                return ClipRect(
                  child: OverflowBox(
                    alignment: const Alignment(-0.08, -1),
                    minWidth: width,
                    maxWidth: width,
                    minHeight: width * 4 / 3,
                    maxHeight: width * 4 / 3,
                    child: const GameAssetImage(
                      assetPath: GameArt.emir,
                      fit: BoxFit.cover,
                      fallback: fallback,
                    ),
                  ),
                );
              },
            )
          : const SizedBox.expand(
              child: GameAssetImage(
                assetPath: GameArt.emir,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                fallback: fallback,
              ),
            ),
    );
  }
}
