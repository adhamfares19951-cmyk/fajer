import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../art/game_art.dart';
import '../audio/game_audio.dart';
import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/currency_icon.dart';
import '../widgets/game_asset_image.dart';
import 'game_ui_kit.dart';

/// Shared pieces of the new screens, drawn from `assets/ui/kit2/`.
/// Screens put these together and never draw a frame, a tile or a header themselves.
abstract final class Kit2Colors {
  static const top = Color(0xFF16233A);
  static const bottom = Color(0xFF0A1220);
  static const line = Color(0xFFD9A441);
  static const title = Color(0xFFFFE7A3);
  static const mine = Color(0xFF6FCB74);
  static const theirs = Color(0xFFF08080);
  static const info = Color(0xFF7FC4F2);
  static const wounded = Color(0xFFE8B84A);
}

const _textShadow = [
  Shadow(color: Colors.black, blurRadius: 3),
  Shadow(color: Colors.black, blurRadius: 2),
];

/// A frame of `kit2` whose ornaments keep their shape: only the plain middle stretches.
class _Frame extends StatelessWidget {
  const _Frame(
    this.piece, {
    required this.cap,
    required this.edge,
    required this.scale,
    this.child,
  });

  final String piece;

  /// Ends that are not stretched, in source pixels: left and right, top and bottom.
  final double cap;
  final double edge;

  /// Source pixels for each logical pixel.
  final double scale;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          Positioned.fill(
            child: KitImage(
              path: GameArt.kit2(piece),
              painter: (image) => _FramePainter(image, cap, edge, scale),
              fallback: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF14223A),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x99D9A441)),
                ),
              ),
            ),
          ),
          if (child != null) child!,
        ],
      );
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.image, this.cap, this.edge, this.scale);

  final ui.Image image;
  final double cap;
  final double edge;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final w = image.width.toDouble(), h = image.height.toDouble();
    // Boxes smaller than the ornaments squeeze them instead of overlapping them.
    final dx = math.min(cap / scale, size.width / 2);
    final dy = math.min(edge / scale, size.height / 2);
    final fromX = [0.0, cap, w - cap, w], fromY = [0.0, edge, h - edge, h];
    final toX = [0.0, dx, size.width - dx, size.width];
    final toY = [0.0, dy, size.height - dy, size.height];
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      // Soft edges would show a line where the pieces meet.
      ..isAntiAlias = false;
    for (var x = 0; x < 3; x++) {
      for (var y = 0; y < 3; y++) {
        final to = Rect.fromLTRB(toX[x], toY[y], toX[x + 1], toY[y + 1]);
        if (to.isEmpty) continue;
        canvas.drawImageRect(
          image,
          Rect.fromLTRB(fromX[x], fromY[y], fromX[x + 1], fromY[y + 1]),
          to,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.image != image;
}

/// Full screen with one header, optional [tabs], a [body] and fixed buttons under it.
class Kit2Screen extends StatelessWidget {
  const Kit2Screen({
    super.key,
    required this.title,
    required this.body,
    this.trailing,
    this.tabs,
    this.bottom,
  });

  final String title;
  final Widget body;

  /// Balance or help, on the far side of the header.
  final Widget? trailing;
  final Widget? tabs;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Kit2Colors.bottom,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Kit2Colors.top, Kit2Colors.bottom],
            ),
          ),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Kit2Header(title: title, trailing: trailing),
                if (tabs != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                    child: tabs,
                  ),
                Expanded(child: body),
                if (bottom != null) bottom!,
              ],
            ),
          ),
        ),
      );
}

/// Back button, title and balance on full-width `header_strip`.
class Kit2Header extends StatelessWidget {
  const Kit2Header({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  static const _height = 52.0;

  @override
  Widget build(BuildContext context) {
    final sideInset = trailing == null ? 60.0 : 104.0;
    return SizedBox(
      height: _height,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: GameAssetImage(
              assetPath: GameArt.kit2('header_strip'),
              fit: BoxFit.fill,
              decodeWidth: MediaQuery.sizeOf(context).width,
              fallback: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xFF10203B),
                  border: Border(
                    top: BorderSide(color: Kit2Colors.line, width: 1.5),
                    bottom: BorderSide(color: Kit2Colors.line, width: 1.5),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: sideInset),
              child: Center(
                child: Semantics(
                  header: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      title,
                      maxLines: 1,
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        shadows: _textShadow,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            start: 8,
            child: Kit2RoundButton(
              label: MaterialLocalizations.of(context).backButtonTooltip,
              onTap: () => Navigator.of(context).maybePop(),
              child: const Icon(Icons.arrow_back_ios_new,
                  size: 18, color: Kit2Colors.title),
            ),
          ),
          if (trailing != null)
            PositionedDirectional(end: 10, child: trailing!),
        ],
      ),
    );
  }
}

/// The player's gold, for the far side of a header.
class Kit2GoldBalance extends StatelessWidget {
  const Kit2GoldBalance({super.key, required this.gold});

  final int gold;

  @override
  Widget build(BuildContext context) => Container(
        height: 28,
        constraints: const BoxConstraints(maxWidth: 88),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xF20A1220),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x99D9A441)),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              const CurrencyIcon.gold(size: 16),
              const SizedBox(width: 4),
              Text(
                AppStrings.of(context).compactAmount(gold),
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      );
}

/// Round gold-rimmed button with a picture or a sign on it.
class Kit2RoundButton extends StatelessWidget {
  const Kit2RoundButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.size = 44,
  });

  /// Read out loud; not shown.
  final String label;
  final VoidCallback? onTap;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap == null
              ? null
              : () {
                  GameAudio.instance.playSfx(GameSfx.buttonClick);
                  onTap!();
                },
          child: SizedBox.square(
            dimension: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                GameAssetImage(
                  assetPath: GameArt.kit2('round_button'),
                  width: size,
                  height: size,
                  decodeWidth: size,
                  fallback: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF152538),
                      border: Border.all(color: Kit2Colors.line),
                    ),
                    child: SizedBox.square(dimension: size),
                  ),
                ),
                child,
              ],
            ),
          ),
        ),
      );
}

/// One choice of [Kit2Tabs]. [count] is shown as a small red number.
typedef Kit2Tab<T> = ({T value, String label, int count});

/// Flat tabs standing on the content under them; the chosen one is lit.
class Kit2Tabs<T> extends StatelessWidget {
  const Kit2Tabs({
    super.key,
    required this.items,
    required this.current,
    required this.onChanged,
  });

  final List<Kit2Tab<T>> items;
  final T current;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (final (i, tab) in items.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: _tab(tab)),
          ],
        ],
      );

  Widget _tab(Kit2Tab<T> tab) {
    final active = tab.value == current;
    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(tab.value),
        child: Container(
          // 44dp touch target around a 40dp visual tab.
          height: 44,
          alignment: Alignment.bottomCenter,
          child: Container(
            height: 40,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: active
                    ? const [Color(0xFF33496F), Color(0xFF1F2F4E)]
                    : const [Color(0xFF0D1626), Color(0xFF0A111D)],
              ),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(8)),
              border: Border.all(
                  color: active ? Kit2Colors.line : const Color(0x33D9A441)),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                children: [
                  Text(
                    tab.label,
                    style: TextStyle(
                      color: active ? Kit2Colors.title : AppTheme.sand,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (tab.count > 0) ...[
                    const SizedBox(width: 5),
                    Container(
                      constraints: const BoxConstraints(minWidth: 18),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD32F2F),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        tab.count > 99 ? '99+' : '${tab.count}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Coded gold-accented section bar, 30dp tall.
class Kit2Section extends StatelessWidget {
  const Kit2Section(this.title, {super.key});

  final String title;

  static const _height = 30.0;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 7, bottom: 5),
        child: Container(
          height: _height,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.centerStart,
              end: AlignmentDirectional.centerEnd,
              colors: [
                Color(0x52D9A441),
                Color(0x1FD9A441),
                Color(0x00D9A441),
              ],
            ),
            borderRadius: BorderRadiusDirectional.horizontal(
              start: Radius.circular(2),
              end: Radius.circular(4),
            ),
          ),
          child: Row(
            children: [
              const SizedBox(
                width: 4,
                height: _height,
                child: ColoredBox(color: Color(0xFFE5B84B)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        title,
                        maxLines: 1,
                        style: const TextStyle(
                          color: Kit2Colors.title,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w900,
                          shadows: _textShadow,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      );
}

/// The one tile of the game: a picture on the colour of its rarity, its size above and
/// the number owned below.
class ItemTile extends StatelessWidget {
  const ItemTile({
    super.key,
    required this.picture,
    required this.name,
    this.rarity = GameRarity.common,
    this.top,
    this.bottom,
    this.cornerBadge,
    this.cornerBadgeSemantic,
    this.selected = false,
    this.onTap,
    this.fallbackIcon = Icons.inventory_2_outlined,
  });

  final String picture;

  /// Read out loud; what the picture alone does not say.
  final String name;
  final GameRarity rarity;
  final String? top;
  final String? bottom;

  /// Small gold corner badge (e.g. troop tier), clear of the artwork's top center.
  final String? cornerBadge;
  final String? cornerBadgeSemantic;
  final bool selected;
  final VoidCallback? onTap;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(10);
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: [
        name,
        if (cornerBadgeSemantic != null)
          cornerBadgeSemantic
        else if (cornerBadge != null)
          cornerBadge,
        if (top != null) top,
        if (bottom != null) bottom,
      ].join(' · '),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: selected
                  ? const [
                      BoxShadow(
                        color: Color(0xCCFFFFFF),
                        blurRadius: 10,
                        spreadRadius: 1.5,
                      ),
                      BoxShadow(
                        color: Color(0x66FFE7A3),
                        blurRadius: 14,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            foregroundDecoration: selected
                ? BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(color: Colors.white, width: 2.5),
                  )
                : null,
            child: LayoutBuilder(builder: (context, box) {
              final side = box.maxWidth;
              return Stack(
                fit: StackFit.expand,
                children: [
                  GameAssetImage(
                    assetPath: GameArt.rarityTile(rarity),
                    fit: BoxFit.fill,
                    decodeWidth: side,
                    fallback: const DecoratedBox(
                      decoration: BoxDecoration(color: Color(0xFF1B2A42)),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      side * .07,
                      side * (top == null ? .07 : .13),
                      side * .07,
                      side * .05,
                    ),
                    child: GameAssetImage(
                      assetPath: picture,
                      decodeWidth: side,
                      fallback: Icon(fallbackIcon,
                          size: side * .4, color: Kit2Colors.title),
                    ),
                  ),
                  if (top != null)
                    Positioned(
                      top: side * .07,
                      left: side * .07,
                      right: side * .07,
                      child: _TileText(top!, alignment: Alignment.center),
                    ),
                  if (cornerBadge != null)
                    PositionedDirectional(
                      top: side * .07,
                      end: side * .07,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 19),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 1),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0A93C),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          cornerBadge!,
                          style: const TextStyle(
                            color: Color(0xFF2A1606),
                            fontSize: 12,
                            height: 1.25,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  if (bottom != null)
                    PositionedDirectional(
                      bottom: side * .07,
                      start: side * .09,
                      end: side * .09,
                      child: _TileText(bottom!,
                          alignment: AlignmentDirectional.centerEnd),
                    ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _TileText extends StatelessWidget {
  const _TileText(this.text, {required this.alignment});

  final String text;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: Text(
          text,
          maxLines: 1,
          style: const TextStyle(
            color: Color(0xFFFFF6D8),
            fontSize: 13.5,
            height: 1.15,
            fontWeight: FontWeight.w900,
            shadows: [
              Shadow(color: Colors.black, blurRadius: 2),
              Shadow(color: Colors.black, blurRadius: 3),
              Shadow(color: Colors.black, blurRadius: 5),
            ],
          ),
        ),
      );
}

/// Rows of equal tiles, as many as [columns] in a row.
class TileGrid extends StatelessWidget {
  const TileGrid({
    super.key,
    required this.children,
    this.columns = 4,
    this.gap = 8,
    this.centered = false,
  });

  final List<Widget> children;
  final int columns;
  final double gap;

  /// Centers a last row that is not full.
  final bool centered;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final width = (box.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            alignment: centered ? WrapAlignment.center : WrapAlignment.start,
            children: [
              // Rounded down so a full row never wraps.
              for (final child in children)
                SizedBox(
                    width: (width * 100).floorToDouble() / 100, child: child),
            ],
          );
        },
      );
}

/// A hero in a grid: picture on the rarity colour, level, stars and name. One not yet
/// recruited is grey and shows how many shards are there.
class HeroTile extends StatelessWidget {
  const HeroTile({
    super.key,
    required this.heroKey,
    required this.name,
    required this.rarity,
    this.level = 0,
    this.stars = 0,
    this.owned = true,
    this.shardProgress = 0,
    this.onTap,
  });

  final String heroKey;
  final String name;

  /// `common`, `rare` or `legendary`, as the server says it.
  final String rarity;
  final int level;
  final int stars;
  final bool owned;

  /// 0 to 1, for a hero not yet recruited.
  final double shardProgress;
  final VoidCallback? onTap;

  static const _grey = ColorFilter.matrix(<double>[
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final tile = ItemTile(
      picture: GameArt.hero(heroKey),
      name: name,
      rarity: GameArt.heroRarity(rarity),
      fallbackIcon: Icons.person,
    );
    // One button for the whole tile, the name included.
    return Semantics(
      button: onTap != null,
      label: owned ? '$name · $level' : name,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              children: [
                owned ? tile : ColorFiltered(colorFilter: _grey, child: tile),
                if (owned)
                  PositionedDirectional(
                    top: 8,
                    start: 10,
                    child: IgnorePointer(
                      child: _TileText('$level', alignment: Alignment.center),
                    ),
                  ),
                if (owned && stars > 0)
                  PositionedDirectional(
                    bottom: 5,
                    start: 4,
                    end: 4,
                    child: IgnorePointer(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < stars; i++)
                              const Icon(
                                Icons.star,
                                size: 12,
                                color: Kit2Colors.title,
                                shadows: _textShadow,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            TwoLineName(name, fontSize: 12, fontWeight: FontWeight.w700),
            if (!owned) ...[
              const SizedBox(height: 3),
              Kit2Bar(parts: [
                (shardProgress.clamp(0, 1).toDouble(), Kit2Colors.line)
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

/// A name under a picture. It may take two lines, and always keeps the height of two so
/// the tiles of a row stay level; a longer one shrinks instead of being cut.
class TwoLineName extends StatelessWidget {
  const TwoLineName(
    this.name, {
    super.key,
    required this.fontSize,
    this.color = AppTheme.ivory,
    this.fontWeight = FontWeight.w800,
  });

  final String name;
  final double fontSize;
  final Color color;
  final FontWeight fontWeight;

  static const _lineHeight = 1.3;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final line = scaler.scale(fontSize) * _lineHeight;
    final style = TextStyle(
      color: color,
      fontSize: fontSize,
      height: _lineHeight,
      fontWeight: fontWeight,
    );
    return SizedBox(
      height: (line * 2).ceilToDouble(),
      child: LayoutBuilder(
        builder: (context, box) {
          // A word wider than the tile gets smaller letters, never a break inside it.
          final word = _widestWord(context, style, scaler);
          final fit = word > box.maxWidth ? box.maxWidth / word : 1.0;
          return FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: box.maxWidth,
              child: Text(
                name,
                textAlign: TextAlign.center,
                style: style.copyWith(fontSize: fontSize * fit),
              ),
            ),
          );
        },
      ),
    );
  }

  double _widestWord(BuildContext context, TextStyle style, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(
        text: name.replaceAll(' ', '\n'),
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: scaler,
    )..layout();
    // A pixel to spare, so rounding never pushes the last letter down.
    final width = painter.width + 1;
    painter.dispose();
    return width;
  }
}

/// Slim bar filled from the start with one or more colours. Parts are fractions of 1.
class Kit2Bar extends StatelessWidget {
  const Kit2Bar({super.key, required this.parts, this.height = 7});

  final List<(double, Color)> parts;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: ColoredBox(
          color: const Color(0xFF05080E),
          child: SizedBox(
            height: height,
            child: LayoutBuilder(
              builder: (_, box) => Row(
                children: [
                  for (final (part, color) in parts)
                    ColoredBox(
                      color: color,
                      child: SizedBox(
                          width: box.maxWidth * part.clamp(0, 1),
                          height: height),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Content on the ornamented `list_card` frame.
class Kit2Card extends StatelessWidget {
  const Kit2Card({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 12),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _Frame(
          'list_card',
          cap: 110,
          edge: 50,
          scale: 3.4,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            width: double.infinity,
            padding: padding,
            // As tall as its content, also in the middle of an empty screen.
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              heightFactor: 1,
              child: child,
            ),
          ),
        ),
      );
}

/// One row of a list: picture, title, a line under it, a bar, and one button.
class Kit2ListRow extends StatelessWidget {
  const Kit2ListRow({
    super.key,
    required this.picture,
    required this.title,
    this.subtitle,
    this.progress,
    this.action,
    this.onTap,
    this.pictureSize = 46,
  });

  final String picture;
  final String title;
  final String? subtitle;
  final double? progress;
  final Widget? action;
  final VoidCallback? onTap;
  final double pictureSize;

  @override
  Widget build(BuildContext context) => Kit2Card(
        onTap: onTap,
        child: Row(
          children: [
            GameAssetImage(
              assetPath: picture,
              width: pictureSize,
              height: pictureSize,
              decodeWidth: pictureSize,
              fallback: Icon(Icons.image_not_supported_outlined,
                  size: pictureSize * .6, color: Kit2Colors.title),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: AppTheme.sand, fontSize: 12),
                    ),
                  if (progress != null) ...[
                    const SizedBox(height: 5),
                    Kit2Bar(parts: [(progress!, Kit2Colors.line)]),
                  ],
                ],
              ),
            ),
            if (action != null) ...[const SizedBox(width: 8), action!],
          ],
        ),
      );
}

/// A wide card on a picture: events, parts of the alliance, reports of the log.
class PictureCard extends StatelessWidget {
  const PictureCard({
    super.key,
    required this.picture,
    required this.title,
    this.lines = const [],
    this.badge,
    this.accent = Kit2Colors.line,
    this.titleColor = Kit2Colors.title,
    this.unread = false,
    this.checked,
    this.onTap,
    this.onLongPress,
  });

  final String picture;
  final String title;
  final List<String> lines;

  /// Time or countdown at the far bottom corner.
  final String? badge;
  final Color accent;
  final Color titleColor;
  final bool unread;

  /// Shows a tick box when not null.
  final bool? checked;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final box = BorderRadius.circular(10);
    return Semantics(
      button: true,
      checked: checked,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          constraints: const BoxConstraints(minHeight: 92),
          foregroundDecoration: BoxDecoration(
            borderRadius: box,
            border: Border.all(
                color: (checked ?? false) ? Kit2Colors.title : accent,
                width: (checked ?? false) ? 2.4 : 1.2),
          ),
          child: ClipRRect(
            borderRadius: box,
            child: Stack(
              children: [
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (_, size) => GameAssetImage(
                      assetPath: picture,
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, -.2),
                      decodeWidth: size.maxWidth,
                      fallback: const ColoredBox(color: Color(0xFF1B2A42)),
                    ),
                  ),
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.centerStart,
                        end: AlignmentDirectional.centerEnd,
                        colors: [
                          Color(0xF20B1526),
                          Color(0xC70B1526),
                          Color(0x590B1526),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 12, 10),
                  child: Row(
                    children: [
                      if (checked != null) ...[
                        Icon(
                            checked!
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            color: Kit2Colors.title),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: titleColor,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                      shadows: _textShadow,
                                    ),
                                  ),
                                ),
                                if (unread) ...[
                                  const SizedBox(width: 6),
                                  const CircleAvatar(
                                      radius: 4.5,
                                      backgroundColor: Color(0xFFE05246)),
                                ],
                              ],
                            ),
                            for (final (i, line) in lines.indexed)
                              Padding(
                                // Clear of the time in the corner.
                                padding: EdgeInsetsDirectional.only(
                                    end: i == lines.length - 1 && badge != null
                                        ? 76
                                        : 0),
                                child: Text(
                                  line,
                                  // The badge takes a third of this line's width.
                                  maxLines: i == lines.length - 1 ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.ivory,
                                    fontSize: 13,
                                    height: 1.45,
                                    fontWeight: FontWeight.w600,
                                    shadows: _textShadow,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (badge != null)
                  PositionedDirectional(
                      bottom: 7, end: 8, child: Kit2Badge(badge!)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small dark label over a picture.
class Kit2Badge extends StatelessWidget {
  const Kit2Badge(this.text, {super.key, this.color = AppTheme.ivory});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(maxWidth: 170),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xD90A111C),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.w800),
        ),
      );
}

/// A short fact that helps ([good]) or hurts, or neither when null.
class Kit2Chip extends StatelessWidget {
  const Kit2Chip(this.text, {super.key, this.good, this.arrow = false});

  final String text;
  final bool? good;
  final bool arrow;

  @override
  Widget build(BuildContext context) {
    final color = switch (good) {
      true => const Color(0xFF8BE090),
      false => const Color(0xFFFF9F97),
      null => Kit2Colors.title,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
            color.withValues(alpha: .16), const Color(0xFF0C1524)),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: .7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (arrow && good != null)
            Icon(good! ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                size: 18, color: color),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                  color: color, fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// One button of [Kit2ActionBar]. A null [onTap] is drawn faded.
typedef Kit2Action = ({IconData icon, String label, VoidCallback? onTap});

/// Fixed row of actions at the bottom of a screen.
class Kit2ActionBar extends StatelessWidget {
  const Kit2ActionBar({super.key, required this.actions});

  final List<Kit2Action> actions;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          color: Color(0xF2080E18),
          border: Border(top: BorderSide(color: Color(0x88D9A441))),
        ),
        child: Row(
          children: [
            for (final a in actions)
              Expanded(
                child: Semantics(
                  button: true,
                  enabled: a.onTap != null,
                  child: InkWell(
                    onTap: a.onTap,
                    child: Opacity(
                      opacity: a.onTap == null ? .4 : 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(a.icon, size: 23, color: Kit2Colors.title),
                            const SizedBox(height: 2),
                            Text(
                              a.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// Picture across the top of a screen, dark at its foot so text reads on it.
class Kit2Banner extends StatelessWidget {
  const Kit2Banner({
    super.key,
    required this.picture,
    required this.height,
    this.children = const [],
  });

  final String picture;
  final double height;

  /// Laid over the picture, as in a [Stack].
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              GameAssetImage(
                assetPath: picture,
                fit: BoxFit.cover,
                decodeWidth: MediaQuery.sizeOf(context).width,
                fallback: const ColoredBox(color: Color(0xFF1B2A42)),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x330B1526), Color(0xE60B1526)],
                  ),
                ),
              ),
              ...children,
            ],
          ),
        ),
      );
}

const _panel = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF1B2B47), Color(0xFF0B1322)],
  ),
);

/// Small window over a screen: title, content, and its buttons under it.
class Kit2Dialog extends StatelessWidget {
  const Kit2Dialog({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
  });

  final String title;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(20),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          clipBehavior: Clip.antiAlias,
          decoration: _panel.copyWith(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Kit2Colors.line, width: 1.4),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _PanelTitle(title),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      child,
                      for (final action in actions) ...[
                        const SizedBox(height: 12),
                        action,
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Window rising from the foot of the screen, for `showModalBottomSheet`.
class Kit2Sheet extends StatelessWidget {
  const Kit2Sheet({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .85),
        decoration: _panel.copyWith(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          border: Border.all(color: Kit2Colors.line, width: 1.4),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _PanelTitle(title),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                    child: child,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _PanelTitle extends StatelessWidget {
  const _PanelTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: const BoxDecoration(
          color: Color(0x66122744),
          border: Border(bottom: BorderSide(color: Color(0x88D9A441))),
        ),
        child: Semantics(
          header: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              style: const TextStyle(
                color: Kit2Colors.title,
                fontSize: 17,
                fontWeight: FontWeight.w900,
                shadows: _textShadow,
              ),
            ),
          ),
        ),
      );
}

/// A screen that could not load: why, and a button to try again.
class Kit2LoadError extends StatelessWidget {
  const Kit2LoadError({
    super.key,
    required this.message,
    required this.onRetry,
    this.retryKey = const ValueKey('load_retry_button'),
  });

  final String message;
  final VoidCallback onRetry;
  final Key retryKey;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Kit2Card(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 36,
                  color: Kit2Colors.title,
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 14),
                GameButton(
                  key: retryKey,
                  label: AppStrings.of(context).retry,
                  icon: Icons.refresh,
                  height: 42,
                  onTap: onRetry,
                ),
              ],
            ),
          ),
        ),
      );
}

/// Nothing here yet, said by the adviser.
class Kit2Empty extends StatelessWidget {
  const Kit2Empty(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              GameAssetImage(
                assetPath: GameArt.advisor('welcome'),
                width: 170,
                height: 170,
                decodeWidth: 170,
                fallback: const SizedBox.shrink(),
              ),
              Kit2Card(
                child: Center(
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppTheme.ivory, fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
