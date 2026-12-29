import 'package:flutter/material.dart';


/// Displays a bundled `.webp` (or any) game asset when present, and falls back
/// cleanly to [fallback] with zero exceptions when the art file has not been
/// dropped into `app/assets/` yet.
class GameAssetImage extends StatelessWidget {
  const GameAssetImage({
    super.key,
    required this.assetPath,
    required this.fallback,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.borderRadius,
    this.decodeWidth,
  });

  final String assetPath;
  final Widget fallback;
  final double? width;
  final double? height;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final BorderRadius? borderRadius;

  /// Width the picture is really drawn at, so no more pixels than needed are kept.
  final double? decodeWidth;

  @override
  Widget build(BuildContext context) {
    Widget child = Image.asset(
      assetPath,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      filterQuality: FilterQuality.medium,
      cacheWidth: decodeWidth == null
          ? null
          : (decodeWidth! * MediaQuery.devicePixelRatioOf(context)).ceil(),
      errorBuilder: (_, __, ___) => fallback,
    );

    if (borderRadius != null) {
      child = ClipRRect(borderRadius: borderRadius!, child: child);
    }

    return child;
  }
}
