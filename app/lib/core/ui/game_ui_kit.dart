import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/game_asset_image.dart';

/// Shared Andalusian UI Kit built over `app/assets/ui/bg/*.webp` and
/// `app/assets/ui/kit/*.webp` (see `KIT-NOTES.txt`). Every widget degrades
/// gracefully to coded styling with zero exceptions if an asset is missing.

enum GameButtonVariant { gold, green, red }

/// Full-screen scaffold with an Andalusian background image (`assets/ui/bg/<bgKey>.webp`)
/// and a configurable dark scrim (`0.25–0.35`, default `0.32`) for crisp readability.
class GameScreenScaffold extends StatelessWidget {
  const GameScreenScaffold({
    super.key,
    required this.bgKey,
    required this.body,
    this.appBar,
    this.scrimOpacity = 0.32,
    this.useSafeArea = true,
  });

  final String bgKey;
  final Widget body;
  final PreferredSizeWidget? appBar;
  final double scrimOpacity;
  final bool useSafeArea;

  @override
  Widget build(BuildContext context) {
    final content = useSafeArea ? SafeArea(child: body) : body;

    return Scaffold(
      backgroundColor: const Color(0xFF0A131E),
      appBar: appBar,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background art with dark Andalusian gradient fallback.
          Image.asset(
            GameAssetImage.uiBg(bgKey),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.35),
                  radius: 1.25,
                  colors: [
                    Color(0xFF1F2A3A),
                    Color(0xFF0E1724),
                    Color(0xFF070D15),
                  ],
                ),
              ),
            ),
          ),
          // 25–35% dark scrim for text contrast.
          ColoredBox(
            color: Colors.black.withValues(alpha: scrimOpacity.clamp(0.0, 0.85)),
          ),
          content,
        ],
      ),
    );
  }
}

/// Reusable ornamental close/back button backed by `assets/ui/kit/close_button.webp`.
class GameCloseButton extends StatelessWidget {
  const GameCloseButton({
    super.key,
    required this.onTap,
    this.size = 38,
  });

  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: GameAssetImage(
          assetPath: GameAssetImage.uiKit('close_button'),
          width: size,
          height: size,
          fit: BoxFit.contain,
          fallback: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF152538),
              border: Border.all(color: const Color(0x88D9A441)),
            ),
            child: const Icon(Icons.arrow_back_ios_new,
                size: 17, color: Color(0xFFF3CF7A)),
          ),
        ),
      ),
    );
  }
}

/// 9-slice Andalusian parchment panel (`assets/ui/kit/panel_frame.webp`, `768×748`).
/// Scaled at `4.0` (`192×187` logical) with `24dp` insets (~12.5% per side).
class GamePanel extends StatelessWidget {
  const GamePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsetsDirectional.all(18),
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final panel = Stack(
      children: [
        Positioned.fill(
          child: Image(
            image: ExactAssetImage(
              GameAssetImage.uiKit('panel_frame'),
              scale: 4.0,
            ),
            centerSlice: const Rect.fromLTRB(24, 24, 168, 163),
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xDD121E2C),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0x88D9A441), width: 1.4),
              ),
            ),
          ),
        ),
        Padding(padding: padding, child: child),
      ],
    );

    if (margin != null) {
      return Padding(padding: margin!, child: panel);
    }
    return panel;
  }
}

/// 3-slice horizontally stretched Andalusian button (`button_gold` / `button_green` / `button_red`).
class GameButton extends StatelessWidget {
  const GameButton({
    super.key,
    required this.label,
    required this.onTap,
    this.variant = GameButtonVariant.gold,
    this.icon,
    this.enabled = true,
    this.height = 46,
  });

  final String label;
  final VoidCallback? onTap;
  final GameButtonVariant variant;
  final IconData? icon;
  final bool enabled;
  final double height;

  (String, double, Rect, List<Color>, Color) get _spec => switch (variant) {
        GameButtonVariant.gold => (
            'button_gold',
            4.0, // 768x167 -> 192x41.75
            const Rect.fromLTRB(28, 10, 164, 31),
            const [Color(0xFFE9BA58), Color(0xFFA86F16)],
            const Color(0xFF241704),
          ),
        GameButtonVariant.green => (
            'button_green',
            4.0, // 768x197 -> 192x49.25
            const Rect.fromLTRB(28, 12, 164, 37),
            const [Color(0xFF42A866), Color(0xFF22663B)],
            Colors.white,
          ),
        GameButtonVariant.red => (
            'button_red',
            5.0, // 768x271 -> 153.6x54.2
            const Rect.fromLTRB(24, 14, 129, 40),
            const [Color(0xFFD04F43), Color(0xFF8C2820)],
            Colors.white,
          ),
      };

  @override
  Widget build(BuildContext context) {
    final (piece, scale, slice, fallbackGrad, fg) = _spec;
    final active = enabled && onTap != null;

    return GestureDetector(
      onTap: active ? onTap : null,
      child: Opacity(
        opacity: active ? 1.0 : 0.45,
        child: SizedBox(
          height: height,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: Image(
                  image: ExactAssetImage(
                    GameAssetImage.uiKit(piece),
                    scale: scale,
                  ),
                  centerSlice: slice,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, __, ___) => DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: fallbackGrad),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xCCF3CF7A),
                        width: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 17, color: fg),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Arch-shaped tab selector using `tab_active.webp` and `tab_inactive.webp`.
class GameTabs<T> extends StatelessWidget {
  const GameTabs({
    super.key,
    required this.items,
    required this.current,
    required this.onChanged,
  });

  final List<(T, String, IconData)> items;
  final T current;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (value, label, icon) in items)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: GestureDetector(
                onTap: () => onChanged(value),
                child: SizedBox(
                  height: 48,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Image.asset(
                          GameAssetImage.uiKit(
                            value == current ? 'tab_active' : 'tab_inactive',
                          ),
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, __, ___) => DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: value == current
                                  ? const LinearGradient(colors: [
                                      Color(0xFFE9BA58),
                                      Color(0xFFB57C20),
                                    ])
                                  : null,
                              color: value == current
                                  ? null
                                  : const Color(0xFF0E1824),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: value == current
                                    ? const Color(0xFFFFE59E)
                                    : const Color(0x55D9A441),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          items.length >= 4 ? 8 : 12,
                          6,
                          items.length >= 4 ? 8 : 12,
                          2,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              icon,
                              size: items.length >= 4 ? 13 : 16,
                              color: value == current
                                  ? const Color(0xFFFFF4D2)
                                  : AppTheme.sand,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: items.length >= 4 ? 10.5 : 12.5,
                                  fontWeight: FontWeight.w900,
                                  color: value == current
                                      ? const Color(0xFFFFF4D2)
                                      : AppTheme.sand,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 3-slice Andalusian progress bar (`assets/ui/kit/progress_bar.webp`).
class GameProgressBar extends StatelessWidget {
  const GameProgressBar({
    super.key,
    required this.value,
    this.fillColor = const Color(0xFFE0A42B),
    this.label,
    this.height = 20,
  });

  final double value;
  final Color fillColor;
  final String? label;
  final double height;

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0.0, 1.0);

    return SizedBox(
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: clamped,
                    heightFactor: 1.0,
                    child: ColoredBox(color: fillColor),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Image(
              image: ExactAssetImage(
                GameAssetImage.uiKit('progress_bar'),
                scale: 8.0, // 768x246 -> 96x30.75
              ),
              centerSlice: const Rect.fromLTRB(16, 8, 80, 22),
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x99D9A441)),
                ),
              ),
            ),
          ),
          if (label != null)
            Text(
              label!,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
                shadows: [Shadow(color: Colors.black, blurRadius: 3)],
              ),
            ),
        ],
      ),
    );
  }
}

/// Ornate rarity frame drawing [child] BEHIND the transparent WebP frame
/// (`frame_common/rare/legendary` for circles, `card_frame_common/rare/legendary` for 3:4 cards).
class RarityFrame extends StatelessWidget {
  const RarityFrame.circle({
    super.key,
    required this.rarity,
    required this.child,
    this.size = 92,
  })  : isCard = false,
        width = size,
        height = size;

  const RarityFrame.card({
    super.key,
    required this.rarity,
    required this.child,
    this.width = 104,
    this.height = 136,
  })  : isCard = true,
        size = width;

  final String rarity;
  final Widget child;
  final bool isCard;
  final double size;
  final double width;
  final double height;

  String get _normalizedRarity => switch (rarity) {
        'legendary' => 'legendary',
        'rare' => 'rare',
        _ => 'common',
      };

  Color get _fallbackColor => switch (_normalizedRarity) {
        'legendary' => const Color(0xFFE9A825),
        'rare' => const Color(0xFF7C56D9),
        _ => const Color(0xFF3E8B5B),
      };

  @override
  Widget build(BuildContext context) {
    final frameKey =
        '${isCard ? 'card_frame' : 'frame'}_$_normalizedRarity';

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Child portrait/art drawn BEHIND the transparent frame ring/border.
          if (isCard)
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: width * 0.09,
                  vertical: height * 0.08,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: child,
                ),
              ),
            )
          else
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.all(size * 0.11),
                child: ClipOval(child: child),
              ),
            ),
          // Transparent ornamental frame ON TOP of the child.
          Positioned.fill(
            child: IgnorePointer(
              child: Image.asset(
                GameAssetImage.uiKit(frameKey),
                fit: BoxFit.fill,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => DecoratedBox(
                  decoration: BoxDecoration(
                    shape: isCard ? BoxShape.rectangle : BoxShape.circle,
                    borderRadius: isCard ? BorderRadius.circular(12) : null,
                    border: Border.all(color: _fallbackColor, width: 2.5),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Equipment slot icon (`assets/icons/gear/<slot>.webp`) with a coded quality border
/// and optional small set emblem (`assets/icons/sets/<setKey>.webp`) in the corner.
class GearIcon extends StatelessWidget {
  const GearIcon({
    super.key,
    required this.slotType,
    required this.qualityColor,
    required this.fallbackIcon,
    this.setKey,
    this.size = 48,
  });

  final String slotType;
  final Color qualityColor;
  final IconData fallbackIcon;
  final String? setKey;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1A28),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: qualityColor, width: 2),
            ),
            child: GameAssetImage(
              assetPath: GameAssetImage.gear(slotType),
              fit: BoxFit.contain,
              fallback: Icon(fallbackIcon, color: qualityColor, size: size * 0.5),
            ),
          ),
          if (setKey != null && setKey!.isNotEmpty)
            PositionedDirectional(
              bottom: -4,
              end: -4,
              child: Container(
                width: size * 0.44,
                height: size * 0.44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF0A131E),
                  border: Border.all(color: const Color(0xFFF3CF7A), width: 1),
                ),
                child: ClipOval(
                  child: GameAssetImage(
                    assetPath: GameAssetImage.setBadge(setKey!),
                    fit: BoxFit.cover,
                    fallback: const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
