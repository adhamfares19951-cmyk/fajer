import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../art/game_art.dart';
import '../audio/game_audio.dart';
import '../theme/app_theme.dart';
import '../widgets/game_asset_image.dart';
import 'game_polish.dart';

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
            GameArt.uiBg(bgKey),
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
            color:
                Colors.black.withValues(alpha: scrimOpacity.clamp(0.0, 0.85)),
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
          assetPath: GameArt.uiKit('close_button'),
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

/// Carved wooden panel with a tile border (`panel_frame.webp`).
/// [frame] is the size of its corners; the border takes about 0.8 of it.
class GamePanel extends StatelessWidget {
  const GamePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsetsDirectional.all(18),
    this.margin,
    this.frame = 30,
    this.highlight = false,
  });

  /// Thin frame for cards inside a list.
  const GamePanel.card({
    super.key,
    required this.child,
    this.padding = const EdgeInsetsDirectional.all(20),
    this.margin,
    this.frame = 18,
    this.highlight = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double frame;

  /// Warm glow for the chosen or active card.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final panel = Stack(
      // The child keeps the width the card was given, as it would in a Container.
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: KitImage(
            path: GameArt.uiKit('panel_frame'),
            painter: (image) => _PanelPainter(image, frame),
            fallback: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xDD121E2C),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0x88D9A441), width: 1.4),
              ),
            ),
          ),
        ),
        if (highlight)
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.all(frame * .4),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0x30F3CF7A),
                  borderRadius: BorderRadius.circular(frame * .5),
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

/// Nine-slice painter for `panel_frame.webp`. The edges are taken from beside the gold
/// star in the middle of each side, so the star is never stretched.
class _PanelPainter extends CustomPainter {
  const _PanelPainter(this.image, this.frame);

  final ui.Image image;
  final double frame;

  /// Corner size in the source, and where the plain edge next to it ends.
  static const _corner = 124.0;
  static const _edgeEnd = 355.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = image.width.toDouble();
    final h = image.height.toDouble();
    final c = math.min(frame, size.shortestSide / 2);
    final paint = Paint()..filterQuality = FilterQuality.medium;

    // Each strip: source from/to, then target from/to. Middles reach half a pixel under
    // the corners so no seam shows.
    List<(double, double, double, double)> strips(
            double source, double target, double middleEnd) =>
        [
          (_corner, middleEnd, c - 0.5, target - c + 0.5),
          (0, _corner, 0, c),
          (source - _corner, source, target - c, target),
        ];

    void draw((double, double, double, double) x,
        (double, double, double, double) y) {
      canvas.drawImageRect(
        image,
        Rect.fromLTRB(x.$1, y.$1, x.$2, y.$2),
        Rect.fromLTRB(x.$3, y.$3, x.$4, y.$4),
        paint,
      );
    }

    final center = (
      strips(w, size.width, w - _corner).first,
      strips(h, size.height, h - _corner).first,
    );
    final xs = strips(w, size.width, _edgeEnd);
    final ys = strips(h, size.height, _edgeEnd);
    draw(center.$1, center.$2);
    for (final end in [1, 2]) {
      draw(xs[0], ys[end]);
      draw(xs[end], ys[0]);
    }
    for (final x in [1, 2]) {
      for (final y in [1, 2]) {
        draw(xs[x], ys[y]);
      }
    }
  }

  @override
  bool shouldRepaint(_PanelPainter old) =>
      old.image != image || old.frame != frame;
}

/// One row of a list on a thin [GamePanel]: picture, title, small line, and an action.
class GameListCard extends StatelessWidget {
  const GameListCard({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.margin = const EdgeInsetsDirectional.only(bottom: 8),
    this.highlight = false,
  });

  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: GamePanel.card(
        margin: margin,
        highlight: highlight,
        padding:
            const EdgeInsetsDirectional.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DefaultTextStyle.merge(
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                    child: title,
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    DefaultTextStyle.merge(
                      style:
                          const TextStyle(color: AppTheme.sand, fontSize: 12),
                      child: subtitle!,
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: trailing,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small choice on a slim bar: wood, or green when chosen. Replaces Material's `ChoiceChip`.
class GameChip extends StatelessWidget {
  const GameChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
    this.locked = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final color = selected ? const Color(0xFFFFF4D2) : AppTheme.sand;

    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 38,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: KitSliceImage(
                  slice: selected ? KitSlice.buttonGreen : KitSlice.resourceBar,
                  fallback: DecoratedBox(
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFF1B6B47)
                          : const Color(0xFF3A2519),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0x88D9A441)),
                    ),
                  ),
                ),
              ),
              Padding(
                // Both arts end in an ornament of about this width.
                padding: const EdgeInsets.symmetric(horizontal: 30),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (locked) ...[
                      Icon(Icons.lock, size: 13, color: color),
                      const SizedBox(width: 4),
                    ] else if (leading != null) ...[
                      leading!,
                      const SizedBox(width: 5),
                    ],
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            color: color,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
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

/// Kit2-styled dialog (no wooden panel) with a title ribbon and kit buttons under the content.
class GameDialog extends StatelessWidget {
  const GameDialog({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
  });

  final String title;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: GameDialogEntrance(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 18, 20, 18),
            decoration: BoxDecoration(
              color: const Color(0xF5111B2E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xCCD9A441), width: 1.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0xAA000000),
                  blurRadius: 20,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: GameTitleRibbon(title: title)),
                  const SizedBox(height: 14),
                  child,
                  for (final action in actions) ...[
                    const SizedBox(height: 12),
                    action,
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

/// 3-slice horizontally stretched Andalusian button (`button_gold` / `button_green` / `button_red`).
class GameButton extends StatefulWidget {
  const GameButton({
    super.key,
    required this.label,
    required this.onTap,
    this.variant = GameButtonVariant.gold,
    this.icon,
    this.leading,
    this.enabled = true,
    this.busy = false,
    this.height = 46,
  });

  final String label;
  final VoidCallback? onTap;
  final GameButtonVariant variant;
  final IconData? icon;

  /// Used in place of [icon], for a picture such as a coin.
  final Widget? leading;
  final bool enabled;

  /// Shows a spinner in place of the icon.
  final bool busy;
  final double height;

  @override
  State<GameButton> createState() => _GameButtonState();
}

class _GameButtonState extends State<GameButton> {
  bool _pressed = false;

  (KitSlice, List<Color>, Color) get _spec => switch (widget.variant) {
        GameButtonVariant.gold => (
            KitSlice.buttonGold,
            const [Color(0xFFE9BA58), Color(0xFFA86F16)],
            const Color(0xFF241704),
          ),
        GameButtonVariant.green => (
            KitSlice.buttonGreen,
            const [Color(0xFF42A866), Color(0xFF22663B)],
            Colors.white,
          ),
        GameButtonVariant.red => (
            KitSlice.buttonRed,
            const [Color(0xFFD04F43), Color(0xFF8C2820)],
            Colors.white,
          ),
      };

  @override
  Widget build(BuildContext context) {
    final (slice, fallbackGrad, fg) = _spec;
    final active = widget.enabled && widget.onTap != null;
    final reduced = GameAudio.instance.reducedMotion;

    return Semantics(
      button: true,
      enabled: active,
      child: GestureDetector(
        onTapDown:
            active && !reduced ? (_) => setState(() => _pressed = true) : null,
        onTapUp: _pressed ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: _pressed ? () => setState(() => _pressed = false) : null,
        onTap: active
            ? () {
                GameAudio.instance.playSfx(GameSfx.buttonClick);
                widget.onTap!();
              }
            : null,
        child: AnimatedScale(
          scale: _pressed && !reduced ? 0.94 : 1.0,
          duration: reduced ? Duration.zero : const Duration(milliseconds: 85),
          curve: Curves.easeOutCubic,
          child: Opacity(
            opacity: active ? 1.0 : 0.45,
            child: SizedBox(
              height: widget.height,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: KitSliceImage(
                      slice: slice,
                      fallback: DecoratedBox(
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
                    // Keeps the label clear of the ornaments, which grow with the height.
                    padding:
                        EdgeInsets.symmetric(horizontal: widget.height * .62),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (widget.busy) ...[
                          SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: fg),
                          ),
                          const SizedBox(width: 6),
                        ] else if (widget.leading != null) ...[
                          widget.leading!,
                          const SizedBox(width: 6),
                        ] else if (widget.icon != null) ...[
                          Icon(widget.icon, size: 17, color: fg),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              style: TextStyle(
                                color: fg,
                                fontWeight: FontWeight.w900,
                                fontSize: widget.height < 40 ? 12.5 : 13.5,
                              ),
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
    );
  }
}

/// How one kit image is cut: fixed left/right caps and a stretched middle (source pixels).
class KitSlice {
  const KitSlice({
    required this.piece,
    required this.cap,
    required this.top,
    required this.bottom,
    this.middleTop,
    this.middleBottom,
    this.middleRight,
    this.endCap,
  });

  /// `assets/ui/kit/<piece>.webp`.
  final String piece;

  /// Width of each end that must not be stretched.
  final double cap;

  /// Source rows that are fitted to the widget height.
  final double top;
  final double bottom;

  /// Rows of the stretched middle, when it is thinner than the caps.
  final double? middleTop;
  final double? middleBottom;

  /// Where the stretched middle ends, when a center ornament must be skipped.
  final double? middleRight;

  /// How much of the far cap is kept, from its inner side (null = all of it).
  final double? endCap;

  double scaleFor(double height) => height / (bottom - top);

  static const buttonGold =
      KitSlice(piece: 'button_gold', cap: 130, top: 0, bottom: 167);
  static const buttonGreen =
      KitSlice(piece: 'button_green', cap: 130, top: 0, bottom: 197);

  /// The red art has ornaments above and below its body (rows 25–247). Only the body is
  /// fitted to the height, so all three buttons look equally tall.
  static const buttonRed = KitSlice(
    piece: 'button_red',
    cap: 130,
    top: 25,
    bottom: 247,
    middleTop: 25,
    middleBottom: 247,
    middleRight: 330,
  );

  static const resourceBar =
      KitSlice(piece: 'resource_bar', cap: 156, top: 0, bottom: 208);

  /// The same bar ending at its gold band: a narrow bar needs the room of the second
  /// flower for its number.
  static const resourceBarShort = KitSlice(
      piece: 'resource_bar', cap: 156, top: 0, bottom: 208, endCap: 43);

  /// The center ornament is skipped, so the bar can have any width.
  static const progressBar = KitSlice(
    piece: 'progress_bar',
    cap: 112,
    top: 14,
    bottom: 232,
    middleTop: 36,
    middleBottom: 210,
    middleRight: 200,
  );

  /// The cloth and its rolled ends. The tall center medallions are left out: they would
  /// be stretched, and would leave no room for a readable title in a 56dp bar.
  static const titleRibbon = KitSlice(
    piece: 'title_ribbon',
    cap: 172,
    top: 68,
    bottom: 360,
    middleTop: 135,
    middleBottom: 296,
  );
}

/// Paints a [KitSlice] in its box; shows [fallback] when the asset is missing.
class KitSliceImage extends StatelessWidget {
  const KitSliceImage({super.key, required this.slice, required this.fallback});

  final KitSlice slice;
  final Widget fallback;

  @override
  Widget build(BuildContext context) => KitImage(
        path: GameArt.uiKit(slice.piece),
        painter: (image) =>
            _KitSlicePainter(image, slice, Directionality.of(context)),
        fallback: fallback,
      );
}

/// Loads the picture at [path] and hands it to [painter].
class KitImage extends StatefulWidget {
  const KitImage({
    super.key,
    required this.path,
    required this.painter,
    required this.fallback,
  });

  final String path;
  final CustomPainter Function(ui.Image image) painter;
  final Widget fallback;

  @override
  State<KitImage> createState() => _KitImageState();
}

class _KitImageState extends State<KitImage> {
  ImageStream? _stream;
  ImageInfo? _info;
  bool _failed = false;

  late final _listener = ImageStreamListener(
    (info, _) {
      if (!mounted) return info.dispose();
      setState(() {
        _info?.dispose();
        _info = info;
        _failed = false;
      });
    },
    onError: (_, __) {
      if (mounted) setState(() => _failed = true);
    },
  );

  void _resolve() {
    final stream = AssetImage(widget.path)
        .resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(KitImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _resolve();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info != null) {
      return CustomPaint(
        size: Size.infinite,
        painter: widget.painter(info.image),
      );
    }
    return _failed ? widget.fallback : const SizedBox.expand();
  }
}

class _KitSlicePainter extends CustomPainter {
  const _KitSlicePainter(this.image, this.slice, this.direction);

  final ui.Image image;
  final KitSlice slice;

  /// Decides which end is the far one.
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = slice.scaleFor(size.height);
    final imageW = image.width.toDouble();
    final imageH = image.height.toDouble();
    // Narrow boxes squeeze the caps instead of overlapping them.
    final cap = (slice.cap * scale).clamp(0.0, size.width / 2).toDouble();
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      // Soft edges would show a line where the pieces meet.
      ..isAntiAlias = false;

    void draw(
        double x0, double x1, double y0, double y1, double left, double right) {
      canvas.drawImageRect(
        image,
        Rect.fromLTRB(x0, y0, x1, y1),
        Rect.fromLTRB(
            left, (y0 - slice.top) * scale, right, (y1 - slice.top) * scale),
        paint,
      );
    }

    final ltr = direction == TextDirection.ltr;
    final endCap = slice.endCap ?? slice.cap;
    final leftSource = ltr ? slice.cap : endCap;
    final rightSource = ltr ? endCap : slice.cap;
    final left = cap * leftSource / slice.cap;
    final right = cap * rightSource / slice.cap;

    // The middle reaches half a pixel under the caps so no seam shows.
    draw(
        slice.cap,
        slice.middleRight ?? imageW - slice.cap,
        slice.middleTop ?? 0,
        slice.middleBottom ?? imageH,
        left - 0.5,
        size.width - right + 0.5);
    final top = slice.top;
    final bottom = slice.bottom;
    draw(slice.cap - leftSource, slice.cap, top, bottom, 0, left);
    draw(imageW - slice.cap, imageW - slice.cap + rightSource, top, bottom,
        size.width - right, size.width);
  }

  @override
  bool shouldRepaint(_KitSlicePainter old) =>
      old.image != image || old.slice != slice || old.direction != direction;
}

/// Screen title on the green Andalusian ribbon (`title_ribbon.webp`).
class GameTitleRibbon extends StatelessWidget {
  const GameTitleRibbon({super.key, required this.title, this.height = 48});

  final String title;
  final double height;

  @override
  Widget build(BuildContext context) {
    const slice = KitSlice.titleRibbon;

    return Semantics(
      header: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: KitSliceImage(
                  slice: slice,
                  fallback: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [Color(0xFF1B6B47), Color(0xFF0D3F2A)]),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xCCF3CF7A)),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: slice.cap * slice.scaleFor(height) + 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: TextStyle(
                      color: const Color(0xFFFFF4D2),
                      fontSize: height * 0.32,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                      shadows: const [
                        Shadow(color: Colors.black, blurRadius: 4),
                        Shadow(color: Colors.black, blurRadius: 2),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One resource on the wooden bar (`resource_bar.webp`): icon over the leading ornament,
/// amount on the wood. [full] warns that the warehouse is full; [overCapacity] highlights
/// amounts above warehouse storage (e.g. from chests or loot) in a distinct color.
class GameResourceBar extends StatelessWidget {
  const GameResourceBar({
    super.key,
    required this.icon,
    required this.text,
    this.numericValue,
    this.formatter,
    this.full = false,
    this.overCapacity = false,
    this.height = 28,
  });

  /// About [height] * .5 in size.
  final Widget icon;
  final String text;
  final int? numericValue;
  final String Function(int value)? formatter;
  final bool full;
  final bool overCapacity;
  final double height;

  static const Color overCapacityTextColor = Color(0xFF7CE8FF);
  static const Color overCapacityBorderColor = Color(0xFF3CC8E8);

  @override
  Widget build(BuildContext context) {
    const slice = KitSlice.resourceBarShort;
    final cap = slice.cap * slice.scaleFor(height);
    final endCap = slice.endCap! * slice.scaleFor(height);
    final borderColor = overCapacity
        ? overCapacityBorderColor
        : full
            ? const Color(0xFFE05A52)
            : const Color(0xFFD9A441);
    final textColor = overCapacity
        ? overCapacityTextColor
        : full
            ? const Color(0xFFFF9A90)
            : AppTheme.ivory;

    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: KitSliceImage(
              slice: slice,
              fallback: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFF4A2F20), Color(0xFF2A1A12)]),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0x99D9A441)),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            start: 1,
            top: 0,
            bottom: 0,
            width: cap,
            child: Center(
              child: Container(
                width: height * 0.68,
                height: height * 0.68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xF20E1824),
                  border: Border.all(color: borderColor),
                ),
                child: Center(child: icon),
              ),
            ),
          ),
          PositionedDirectional(
            // Between the icon and the gold band: the number never touches either.
            start: cap + 1,
            end: endCap + 2,
            top: 0,
            bottom: 0,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: numericValue != null && formatter != null
                    ? AnimatedCounter(
                        value: numericValue!,
                        formatter: formatter!,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          shadows: const [
                            Shadow(color: Colors.black, blurRadius: 3)
                          ],
                        ),
                      )
                    : Text(
                        text,
                        maxLines: 1,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          shadows: const [
                            Shadow(color: Colors.black, blurRadius: 3)
                          ],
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

/// Arch-shaped tab selector using `tab_active.webp` and `tab_inactive.webp`.
class GameTabs<T> extends StatelessWidget {
  const GameTabs({
    super.key,
    required this.items,
    required this.current,
    required this.onChanged,
  });

  static const height = 48.0;
  static const _gap = 3.0;

  /// The clear opening of each art, in fractions of the tab. They differ.
  static const _activeOpening = EdgeInsets.fromLTRB(.2, .2, .2, .13);
  static const _inactiveOpening = EdgeInsets.fromLTRB(.225, .22, .225, .08);

  final List<(T, String, IconData)> items;
  final T current;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final tabWidth = constraints.maxWidth / items.length - _gap * 2;
        // One choice for the whole row, so the tabs look alike and nothing
        // jumps when another tab is chosen.
        final fit = _TabFit.choose(
          context,
          [for (final (_, label, _) in items) label],
          Size(
            tabWidth * (1 - _inactiveOpening.horizontal),
            height * (1 - _activeOpening.vertical),
          ),
        );

        return Row(
          children: [
            for (final (value, label, icon) in items)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _gap),
                  child: _tab(value, label, icon, fit, tabWidth),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _tab(
      T value, String label, IconData icon, _TabFit fit, double tabWidth) {
    final active = value == current;
    final color = active ? const Color(0xFFFFF4D2) : AppTheme.sand;
    final opening = active ? _activeOpening : _inactiveOpening;
    final text = Text(
      label,
      textAlign: TextAlign.center,
      style: _TabFit.style.copyWith(fontSize: fit.fontSize, color: color),
    );

    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(value),
        child: SizedBox(
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  GameArt.uiKit(active ? 'tab_active' : 'tab_inactive'),
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, __, ___) => DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: active
                          ? const LinearGradient(
                              colors: [Color(0xFFE9BA58), Color(0xFFB57C20)])
                          : null,
                      color: active ? null : const Color(0xFF0E1824),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: active
                            ? const Color(0xFFFFE59E)
                            : const Color(0x55D9A441),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: tabWidth *
                    (fit.layout == _TabLayout.oneLine ? .16 : opening.left),
                right: tabWidth *
                    (fit.layout == _TabLayout.oneLine ? .16 : opening.right),
                top: height * opening.top,
                bottom: height * opening.bottom,
                child: Center(
                  child: switch (fit.layout) {
                    _TabLayout.iconBeside => FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 16, color: color),
                            const SizedBox(width: 4),
                            text,
                          ],
                        ),
                      ),
                    _TabLayout.iconAbove => FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 14, color: color),
                            text,
                          ],
                        ),
                      ),
                    _TabLayout.labelOnly => FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: tabWidth * (1 - _inactiveOpening.horizontal),
                          child: text,
                        ),
                      ),
                    _TabLayout.oneLine => FittedBox(
                        fit: BoxFit.scaleDown,
                        child: text,
                      ),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _TabLayout {
  iconBeside,
  iconAbove,
  labelOnly,

  /// Too narrow for the longest word: shrinks it instead of cutting it in two.
  oneLine,
}

/// How a row of tabs shows its labels: with the icon when there is room for
/// both, otherwise the label alone, on up to two lines, as large as it fits.
class _TabFit {
  const _TabFit(this.layout, this.fontSize);

  final _TabLayout layout;
  final double fontSize;

  static const style = TextStyle(fontWeight: FontWeight.w900, height: 1.2);

  static _TabFit choose(
      BuildContext context, List<String> labels, Size opening) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );

    // True when every label fits [box] on at most [lines] lines, no word cut.
    bool fits(double fontSize, Size box, int lines) => labels.every((label) {
          painter
            ..text =
                TextSpan(text: label, style: base.copyWith(fontSize: fontSize))
            ..layout();
          // Asked before wrapping: a word already cut reports its pieces.
          if (painter.minIntrinsicWidth > box.width) return false;
          painter.layout(maxWidth: math.max(box.width, 0));
          return painter.height <= box.height &&
              painter.computeLineMetrics().length <= lines;
        });

    try {
      for (final (layout, largest, smallest, box, lines) in [
        (
          _TabLayout.iconBeside,
          12.5,
          11.0,
          Size(opening.width - 20, opening.height),
          1,
        ),
        (
          _TabLayout.iconAbove,
          12.0,
          10.5,
          Size(opening.width, opening.height - 14),
          1,
        ),
        (_TabLayout.labelOnly, 12.5, 8.0, opening, 2),
      ]) {
        for (var size = largest; size >= smallest; size -= .5) {
          if (fits(size, box, lines)) return _TabFit(layout, size);
        }
      }
      return const _TabFit(_TabLayout.oneLine, 10);
    } finally {
      painter.dispose();
    }
  }
}

/// [GameTabs] for the bottom of an app bar, driven by the [DefaultTabController] above it,
/// so swiping a [TabBarView] still works.
class GameTabBar extends StatelessWidget implements PreferredSizeWidget {
  const GameTabBar({super.key, required this.items});

  final List<(String, IconData)> items;

  @override
  Size get preferredSize => const Size.fromHeight(62);

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(11, 4, 11, 10),
      child: ListenableBuilder(
        listenable: controller,
        builder: (_, __) => GameTabs<int>(
          current: controller.index,
          items: [
            for (final (i, (label, icon)) in items.indexed) (i, label, icon),
          ],
          onChanged: controller.animateTo,
        ),
      ),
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
    this.height = 24,
  });

  final double value;
  final Color fillColor;
  final String? label;
  final double height;

  @override
  Widget build(BuildContext context) {
    const slice = KitSlice.progressBar;
    final scale = slice.scaleFor(height);

    return SizedBox(
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: KitSliceImage(
              slice: slice,
              fallback: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF0A111A),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x99D9A441)),
                ),
              ),
            ),
          ),
          // The art is opaque, so the fill lies on its dark channel (rows 72–175).
          Positioned.fill(
            left: 80 * scale,
            right: 80 * scale,
            top: 58 * scale,
            bottom: 57 * scale,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: value.clamp(0.0, 1.0),
                  heightFactor: 1.0,
                  child: ColoredBox(color: fillColor),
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
        foreground = null,
        width = size,
        height = size;

  const RarityFrame.card({
    super.key,
    required this.rarity,
    required this.child,
    this.width = 104,
    this.height = 136,
    this.foreground,
  })  : isCard = true,
        size = width;

  final String rarity;

  /// Art behind the frame.
  final Widget child;

  /// Card content drawn over the frame.
  final Widget? foreground;
  final bool isCard;
  final double size;
  final double width;
  final double height;

  String get _normalizedRarity => switch (rarity) {
        'legendary' => 'legendary',
        'rare' => 'rare',
        _ => 'common',
      };

  /// How far the art behind a card frame is inset, so it fills the opening without
  /// showing outside the frame. Fractions of the card size.
  EdgeInsets get _cardArtInsets => switch (_normalizedRarity) {
        'legendary' => const EdgeInsets.fromLTRB(0.05, 0.12, 0.05, 0.06),
        'rare' => const EdgeInsets.fromLTRB(0.05, 0.06, 0.05, 0.04),
        _ => const EdgeInsets.fromLTRB(0.035, 0.025, 0.035, 0.025),
      };

  /// The clear opening inside the card frame of [rarity], for text and buttons.
  /// Fractions of the card size.
  static EdgeInsets cardOpening(String rarity) => switch (rarity) {
        'legendary' => const EdgeInsets.fromLTRB(0.12, 0.19, 0.12, 0.12),
        'rare' => const EdgeInsets.fromLTRB(0.11, 0.17, 0.11, 0.11),
        _ => const EdgeInsets.fromLTRB(0.08, 0.07, 0.08, 0.07),
      };

  Color get _fallbackColor => switch (_normalizedRarity) {
        'legendary' => const Color(0xFFE9A825),
        'rare' => const Color(0xFF7C56D9),
        _ => const Color(0xFF3E8B5B),
      };

  @override
  Widget build(BuildContext context) {
    final frameKey = '${isCard ? 'card_frame' : 'frame'}_$_normalizedRarity';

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
                padding: EdgeInsets.fromLTRB(
                  _cardArtInsets.left * width,
                  _cardArtInsets.top * height,
                  _cardArtInsets.right * width,
                  _cardArtInsets.bottom * height,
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
                GameArt.uiKit(frameKey),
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
          if (foreground != null) Positioned.fill(child: foreground!),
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
              assetPath: GameArt.gear(slotType),
              fit: BoxFit.contain,
              fallback:
                  Icon(fallbackIcon, color: qualityColor, size: size * 0.5),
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
                    assetPath: GameArt.setBadge(setKey!),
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
