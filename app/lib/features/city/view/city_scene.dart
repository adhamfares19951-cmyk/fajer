import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../bloc/city_cubit.dart';
import '../data/city_badges.dart';
import '../data/guide_step.dart';
import 'building_sprite.dart';
import 'city_iso_scene.dart';
import 'city_label_layout.dart';
import 'guide_spotlight.dart';

/// A place in the city: a fixed spot inside the walls for one building type,
/// a reserved future plot ("قريباً"), or a numbered resource plot outside the walls.
class CitySlot {
  const CitySlot.inside(
    this.type,
    this.center,
    this.width, {
    this.badgeOnly = false,
  })  : plot = null,
        isReserved = false;

  const CitySlot.reserved(this.center, this.width)
      : type = null,
        plot = null,
        badgeOnly = true,
        isReserved = true;

  const CitySlot.plot(this.plot, this.center, this.width)
      : type = null,
        badgeOnly = false,
        isReserved = false;

  final String? type;
  final int? plot;

  /// Bottom-center anchor where the building base meets the ground (world units).
  final Offset center;

  /// Slot width in world units; building images are base-cropped to match this width.
  final double width;

  /// True for structures painted into the ground (e.g. city wall/gate) or reserved spots.
  final bool badgeOnly;

  /// True for reserved future building plots showing a "قريباً" badge.
  final bool isReserved;

  bool get isPlot => plot != null;
}

/// City Ground v2 layout with outskirts (`2896×4344` world space, 2× of `1448×2172`).
/// The inner city ground (`1448×1086`) sits centered at design offset `(0, 543)`.
class CityLayout {
  const CityLayout._();

  static const outskirtsAsset = 'assets/city/city_outskirts.webp';
  static const outskirtsOffsetY = 543.0;
  static const groundDesignHeight = 1086.0;
  static const groundTopWorld = outskirtsOffsetY * 2; // 1086.0
  static const groundHeightWorld = groundDesignHeight * 2; // 2172.0

  static const world = Size(2896, 4344);
  static const center = Offset(1448, 860 + groundTopWorld);

  /// Half-diagonals for fallback code-drawn ground.
  static const wallHalfWidth = 1150.0;
  static const wallHalfHeight = 760.0;

  /// Isometric grid helper used by the fallback code-drawn ground painter.
  static Offset iso(double i, double j) =>
      center + Offset((i - j) * 160, (i + j) * 80);

  /// Maps `(x, y, w)` from the 1448×1086 ground design space to bottom-center world anchor,
  /// shifted down by [outskirtsOffsetY] (543) to sit inside the 1448×2172 outskirts canvas.
  static Offset _ground(double x, double y, double w) =>
      Offset(x * 2, (y + outskirtsOffsetY + w * .25) * 2);

  static final List<CitySlot> slots = [
    CitySlot.inside('palace', _ground(725, 143, 270), 270 * 2),
    CitySlot.inside('hero_hall', _ground(470, 186, 165), 165 * 2),
    CitySlot.inside('house_of_wisdom', _ground(980, 186, 165), 165 * 2),
    CitySlot.inside('drill_ground', _ground(340, 262, 265), 265 * 2),
    CitySlot.inside('market', _ground(1120, 265, 238), 238 * 2),
    CitySlot.inside('mews', _ground(229, 474, 150), 150 * 2),
    CitySlot.inside('hospital', _ground(1216, 474, 150), 150 * 2),
    CitySlot.inside('watchtower', _ground(412, 452, 80), 80 * 2),
    CitySlot.inside('embassy', _ground(1035, 448, 110), 110 * 2),
    CitySlot.inside('infantry_camp', _ground(394, 580, 230), 230 * 2),
    CitySlot.inside('warehouse', _ground(1052, 580, 230), 230 * 2),
    CitySlot.inside('forge', _ground(630, 594, 118), 118 * 2),
    CitySlot.reserved(_ground(817, 594, 118), 118 * 2),
    // Wall / Gate is painted directly on the ground artwork — badge & tap target only.
    CitySlot.inside('wall', _ground(722, 690, 120), 120 * 2, badgeOnly: true),
    // Outer resource plots 1..8 (farm / sawmill / quarry) outside the walls.
    CitySlot.plot(1, _ground(288, 796, 150), 150 * 2),
    CitySlot.plot(2, _ground(458, 828, 150), 150 * 2),
    CitySlot.plot(3, _ground(245, 888, 160), 160 * 2),
    CitySlot.plot(4, _ground(428, 922, 160), 160 * 2),
    CitySlot.plot(5, _ground(984, 828, 150), 150 * 2),
    CitySlot.plot(6, _ground(1155, 795, 150), 150 * 2),
    CitySlot.plot(7, _ground(1013, 922, 160), 160 * 2),
    CitySlot.plot(8, _ground(1195, 885, 160), 160 * 2),
    // Dedicated iron mine plot (opens at Palace 15).
    CitySlot.plot(9, _ground(1240, 1010, 130), 130 * 2),
  ];

  /// Drawing order: what stands lower on the screen is in front.
  static final List<CitySlot> byDepth = [...slots]
    ..sort((a, b) => a.center.dy.compareTo(b.center.dy));
}

/// The drawn city: drag in every direction, pinch to zoom, tap a building or an empty place.
class CityScene extends StatefulWidget {
  const CityScene({
    super.key,
    required this.state,
    required this.onTapSlot,
    this.onRadialAction,
    this.initialSelectedSlot,
    this.sideMenuOpen = true,
    this.useIsoCity = kUseIsometricCity,
    this.topInset,
    this.controller,
  });

  final CityState state;
  final CitySceneController? controller;

  /// Labels never show through the HUD's side column, which is shorter when folded.
  final bool sideMenuOpen;
  final void Function(CitySlot slot) onTapSlot;
  final void Function(CitySlot slot, String action)? onRadialAction;
  final CitySlot? initialSelectedSlot;

  /// Single toggle selecting the new isometric city (`city_iso`) or legacy ground.
  final bool useIsoCity;

  /// Real height of the bars over the city; see [CityIsoScene.topInset].
  final double? topInset;

  /// Widest zoom: the painted city ground always fills the entire screen (zero empty space).
  static double minScaleFor(Size viewport) => math
      .max(
        viewport.width / CityLayout.world.width,
        viewport.height / CityLayout.world.height,
      )
      .clamp(0.05, 1.0)
      .toDouble();

  static const maxScale = 2.2;

  /// Visual scale boost for buildings anchored on their exact base pad.
  static const buildingVisualScale = 1.18;

  /// Opening zoom: as wide as possible while the whole palace shows under the top bars,
  /// which end at [safeTop]. On tall phones that is the widest zoom itself.
  static double startScaleFor(Size viewport, {double safeTop = 0}) {
    final widest = minScaleFor(viewport);
    return ((safeTop + _palaceMargin) / _palaceTop)
        .clamp(widest, widest * 1.8)
        .toDouble();
  }

  static final double _palaceTop = () {
    final palace = CityLayout.slots.firstWhere((s) => s.type == 'palace');
    return palace.center.dy - palace.width * 0.75;
  }();

  /// Room over the palace for the new-player arrow.
  static const _palaceMargin = 40.0;

  /// Building names and unlock hints appear from this zoom, never at the opening one.
  static double namesScaleFor(Size viewport, {double safeTop = 0}) => math.max(
        minScaleFor(viewport) * 1.4,
        startScaleFor(viewport, safeTop: safeTop) * 1.15,
      );

  /// Zero empty void around the world: the ground artwork fills every pixel of the viewport.
  static Offset canvasPadding(Size viewport) => Offset.zero;

  @override
  State<CityScene> createState() => _CitySceneState();
}

class _CitySceneState extends State<CityScene>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final _controller = TransformationController();
  late final AnimationController _ambient = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 32),
  );
  late final AnimationController _upgradeGlow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  );
  Size? _viewport;
  bool _appVisible = true;
  Offset? _upgradeGlowCenter;
  Map<String, int> _lastLevels = const {};

  /// Last tapped place: its name stays visible at any zoom until another tap.
  CitySlot? _selected;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GameAudio.instance.addListener(_syncAmbientTicker);
    _lastLevels = _buildingLevels(widget.state);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAmbientTicker();
  }

  @override
  void didUpdateWidget(covariant CityScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextLevels = _buildingLevels(widget.state);
    for (final entry in nextLevels.entries) {
      final prev = _lastLevels[entry.key];
      if (prev != null && entry.value > prev) {
        _triggerUpgradeGlow(entry.key);
        break;
      }
    }
    _lastLevels = nextLevels;
  }

  Map<String, int> _buildingLevels(CityState s) {
    final city = s.city;
    if (city == null) return const {};
    return {
      for (final b in city.buildings) '${b.type}:${b.plot}': b.level,
    };
  }

  void _triggerUpgradeGlow(String key) {
    GameAudio.instance.playSfx(GameSfx.upgrade);
    if (GameAudio.instance.reducedMotion) return;
    final parts = key.split(':');
    final type = parts.first;
    final plot = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final slot = CityLayout.slots.cast<CitySlot?>().firstWhere(
          (s) => s != null && (plot > 0 ? s.plot == plot : s.type == type),
          orElse: () => null,
        );
    if (slot == null) return;
    setState(() => _upgradeGlowCenter = slot.center - Offset(0, slot.width * 0.45));
    _upgradeGlow.forward(from: 0.0);
  }

  void _syncAmbientTicker() {
    if (!mounted) return;
    final shouldRun = _appVisible &&
        TickerMode.valuesOf(context).enabled &&
        !GameAudio.instance.reducedMotion;
    if (shouldRun && !_ambient.isAnimating) {
      _ambient.repeat();
    } else if (!shouldRun && _ambient.isAnimating) {
      _ambient.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appVisible = state == AppLifecycleState.resumed;
    _syncAmbientTicker();
  }

  void _tapSlot(CitySlot slot) {
    HapticFeedback.selectionClick();
    GameAudio.instance.playSfx(GameSfx.buttonClick);
    setState(() => _selected = slot);
    if (!slot.isReserved) widget.onTapSlot(slot);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GameAudio.instance.removeListener(_syncAmbientTicker);
    _upgradeGlow.dispose();
    _ambient.dispose();
    _controller.dispose();
    super.dispose();
  }

  static double minScaleFor(Size v) => CityScene.minScaleFor(v);
  static Offset canvasPadding(Size v) => CityScene.canvasPadding(v);

  /// Opening camera: the palace right under the top bars, centered sideways.
  Matrix4 _startView(Size viewport, Offset pad, double safeTop) {
    final scale = CityScene.startScaleFor(viewport, safeTop: safeTop);
    final canvas = CityLayout.world + pad * 2;
    final focus = CityLayout.center + pad;

    final rawTx = viewport.width / 2 - focus.dx * scale;
    final rawTy = safeTop +
        CityScene._palaceMargin -
        (CityScene._palaceTop + pad.dy) * scale;
    final minTx = viewport.width - canvas.width * scale;
    final minTy = viewport.height - canvas.height * scale;
    final tx = rawTx.clamp(math.min(0.0, minTx), 0.0).toDouble();
    final ty = rawTy.clamp(math.min(0.0, minTy), 0.0).toDouble();

    // Uniform on z too: InteractiveViewer reads the zoom with getMaxScaleOnAxis(),
    // so a z of 1 would break its min/max limits.
    return Matrix4.diagonal3Values(scale, scale, scale)
      ..setEntry(0, 3, tx)
      ..setEntry(1, 3, ty);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.useIsoCity) {
      return CityIsoScene(
        state: widget.state,
        sideMenuOpen: widget.sideMenuOpen,
        topInset: widget.topInset,
        onTapSlot: widget.onTapSlot,
        onRadialAction: widget.onRadialAction,
        initialSelectedSlot: widget.initialSelectedSlot,
        controller: widget.controller,
      );
    }
    final padding = MediaQuery.paddingOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        // Vertical band not covered by the top bars or the bottom builder pill + menu.
        final guideActive =
            (widget.state.city?.tutorial?['active'] as bool?) ?? false;
        final safeTop = padding.top + (guideActive ? 172.0 : 118.0);
        final safeBottom = viewport.height - padding.bottom - 142.0;

        final pad = canvasPadding(viewport);
        final canvas = CityLayout.world + pad * 2;

        if (_viewport != viewport) {
          _viewport = viewport;
          final target = _startView(viewport, pad, safeTop);
          _controller.value = target;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _controller.value = target;
            }
          });
        }

        return Stack(
          children: [
            // Blurred, darkened copy of the ground behind everything: no black borders.
            const Positioned.fill(child: _AtmosphericBackdrop()),
            Positioned.fill(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: InteractiveViewer(
                  transformationController: _controller,
                  constrained: false,
                  minScale: minScaleFor(viewport),
                  maxScale: CityScene.maxScale,
                  child: SizedBox.fromSize(
                    size: canvas,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: pad.dx, vertical: pad.dy),
                      child: SizedBox.fromSize(
                        size: CityLayout.world,
                        child: Stack(
                          alignment: Alignment.topLeft,
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: GestureDetector(
                                onTap: () => setState(() => _selected = null),
                                child: const _Ground(),
                              ),
                            ),
                            Positioned.fill(
                              child: IgnorePointer(
                                child: AnimatedBuilder(
                                  animation: Listenable.merge(
                                      [_ambient, _upgradeGlow, GameAudio.instance]),
                                  builder: (_, __) => CustomPaint(
                                    painter: _AmbientPainter(
                                      t: _ambient.value,
                                      reducedMotion:
                                          GameAudio.instance.reducedMotion,
                                      upgradeGlowCenter: _upgradeGlowCenter,
                                      upgradeGlowProgress: _upgradeGlow.value,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            for (final slot in CityLayout.byDepth)
                              Builder(
                                builder: (_) {
                                  final drawW = slot.badgeOnly
                                      ? slot.width
                                      : slot.width *
                                          CityScene.buildingVisualScale;
                                  return Positioned(
                                    left: slot.center.dx - drawW / 2,
                                    top: slot.center.dy - drawW,
                                    width: drawW,
                                    height: drawW,
                                    child: Directionality(
                                      textDirection: TextDirection.rtl,
                                      child: _SlotView(
                                        slot: slot,
                                        state: widget.state,
                                        onTap: () => _tapSlot(slot),
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Fixed-size labels, level badges and timers positioned in screen space.
            Positioned.fill(
              child: _OverlayLayer(
                controller: _controller,
                origin: pad,
                viewport: viewport,
                safeTop: safeTop,
                safeBottom: safeBottom,
                sideMenuHeight: widget.sideMenuOpen ? 256 : 40,
                state: widget.state,
                selected: _selected,
                onTapSlot: _tapSlot,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The outskirts backdrop (`1448×2172` → `2896×4344`) with the painted city ground
/// centered at `(0, 543)` design offset (`(0, 1086)` world) and soft edge fading.
class _Ground extends StatelessWidget {
  const _Ground();

  @override
  Widget build(BuildContext context) {
    final asset = BuildingSprite.groundAsset;
    if (asset == null) return const CustomPaint(painter: GroundPainter());

    // 35px fade in 1448×1086 design space (~3.2% of ground height) so no seam shows.
    const fadeStop = 35.0 / CityLayout.groundDesignHeight;

    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          CityLayout.outskirtsAsset,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) =>
              const ColoredBox(color: Color(0xFF4F5A35)),
        ),
        Positioned(
          left: 0,
          top: CityLayout.groundTopWorld,
          width: CityLayout.world.width,
          height: CityLayout.groundHeightWorld,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x00000000),
                Color(0xFFFFFFFF),
                Color(0xFFFFFFFF),
                Color(0x00000000),
              ],
              stops: [0.0, fadeStop, 1.0 - fadeStop, 1.0],
            ).createShader(bounds),
            child: Image.asset(
              asset,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      ],
    );
  }
}

/// Screen-fixed backdrop: the ground ×1.6, blurred (σ12) and 40% darker.
class _AtmosphericBackdrop extends StatelessWidget {
  const _AtmosphericBackdrop();

  @override
  Widget build(BuildContext context) {
    final asset = BuildingSprite.groundAsset;
    return RepaintBoundary(
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFF2E3A22)),
            if (asset != null)
              Transform.scale(
                scale: 1.6,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                      sigmaX: 12, sigmaY: 12, tileMode: TileMode.mirror),
                  child: Image.asset(asset,
                      fit: BoxFit.cover, filterQuality: FilterQuality.low),
                ),
              ),
            const ColoredBox(color: Color(0x66000000)),
          ],
        ),
      ),
    );
  }
}

class _SlotView extends StatelessWidget {
  const _SlotView(
      {required this.slot, required this.state, required this.onTap});

  final CitySlot slot;
  final CityState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Wall/gate (drawn into the ground) & reserved spots show badge/tap area only.
    if (slot.badgeOnly) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onTap,
        child: const SizedBox.expand(),
      );
    }

    final city = state.city!;
    final building = slot.isPlot
        ? city.buildingOnPlot(slot.plot!)
        : city.buildingOfType(slot.type!);

    // Empty outer plots show the painted field; their badge lives in the overlay.
    final artType = building?.type ?? slot.type;

    final artHeight = slot.width;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          // Soft contact shadow (plus a warm pulsing halo while building/upgrading).
          if (artType != null)
            Positioned(
              left: slot.width * 0.08,
              right: slot.width * 0.08,
              top: artHeight - slot.width * 0.24,
              height: slot.width * 0.26,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        Color.fromARGB(building != null ? 92 : 42, 16, 20, 10),
                        const Color(0x0010140A),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (building != null && state.city!.actionFor(building.id) != null)
            Positioned(
              left: slot.width * 0.04,
              right: slot.width * 0.04,
              top: artHeight - slot.width * 0.30,
              height: slot.width * 0.34,
              child: const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [Color(0x66F3CF7A), Color(0x00F3CF7A)],
                    ),
                  ),
                ),
              ),
            ),
          // The picture, standing on its ground point.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: artHeight,
            child: artType == null
                ? const SizedBox.expand()
                : building == null
                    ? BuildingSprite(type: artType, faded: true)
                    : BuildingSprite(
                        type: artType,
                        scaffold: building.level == 0,
                      ),
          ),
        ],
      ),
    );
  }
}

/// Screen-space overlay keeping building names, level badges and timers crisp at any zoom.
/// Labels behind the top resource bars or bottom builder pill/menu are hidden.
/// Green tag over a building with an idle queue or something to collect.
class _ReadyChip extends StatelessWidget {
  const _ReadyChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xF02F7D3B),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: const Color(0xFFBFF0C4), width: 1),
          boxShadow: const [
            BoxShadow(color: Color(0x99000000), blurRadius: 4),
          ],
        ),
        child: Text(
          text,
          maxLines: 1,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w900,
          ),
        ),
      );
}

class _OverlayLayer extends StatelessWidget {
  const _OverlayLayer({
    required this.controller,
    required this.origin,
    required this.viewport,
    required this.safeTop,
    required this.safeBottom,
    required this.sideMenuHeight,
    required this.state,
    required this.selected,
    required this.onTapSlot,
  });

  final TransformationController controller;

  /// Where world (0,0) sits inside the padded canvas.
  final Offset origin;
  final Size viewport;
  final double safeTop;
  final double safeBottom;
  final double sideMenuHeight;
  final CityState state;
  final CitySlot? selected;
  final void Function(CitySlot slot) onTapSlot;

  /// Golden ring under the building the guide waits for, and an arrow over it. When the
  /// building is off screen the arrow stays at the edge and turns towards it.
  List<Widget> _guideMarks(Matrix4 matrix, CitySlot slot, bool menuOnLeft) {
    const half = 24.0;
    final scale = matrix.entry(0, 0);
    final base = MatrixUtils.transformPoint(matrix, origin + slot.center);
    final ring = Size(slot.width * scale * 0.95, slot.width * scale * 0.5);
    final above = base - Offset(0, slot.width * scale * 0.62 + half + 16);

    var at = Offset(
      above.dx.clamp(half + 6, viewport.width - half - 6).toDouble(),
      above.dy.clamp(safeTop + half, safeBottom - half).toDouble(),
    );
    if (at.dy <= safeTop + sideMenuHeight + half) {
      at = Offset(
        menuOnLeft
            ? math.max(at.dx, 96 + half)
            : math.min(at.dx, viewport.width - 96 - half),
        at.dy,
      );
    }
    // Pushed aside by the bars, it turns towards the middle of the building.
    final away = base - Offset(0, slot.width * scale * 0.35) - at;

    return [
      Positioned.fromRect(
        rect: Rect.fromCenter(
          center: base - Offset(0, ring.height * 0.42),
          width: ring.width,
          height: ring.height,
        ),
        child: const GuideGroundGlow(),
      ),
      Positioned(
        key: const Key('guide_building_arrow'),
        left: at.dx - half,
        top: at.dy - half,
        width: half * 2,
        height: half * 2,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTapSlot(slot),
          child: Center(
            child: BouncingGuideArrow(
              angle: at == above ? 0 : math.atan2(-away.dx, away.dy),
            ),
          ),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final now = state.now ?? DateTime.now().toUtc();
    final textStyle =
        DefaultTextStyle.of(context).style.merge(_SlotLabel.nameStyle);
    final textScaler = MediaQuery.textScalerOf(context);
    final nameWidths = <String, double>{};
    final ready = CityBadges.of(city, now, state.canAfford).readyBuildings;
    // The gifts column sits on the trailing side: left in Arabic, right in English.
    final menuOnLeft = Directionality.of(context) == TextDirection.rtl;

    double nameWidth(String name) => nameWidths.putIfAbsent(name, () {
          final painter = TextPainter(
            text: TextSpan(text: name, style: textStyle),
            textDirection: TextDirection.rtl,
            textScaler: textScaler,
            maxLines: 1,
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width;
        });

    return ValueListenableBuilder<Matrix4>(
      valueListenable: controller,
      builder: (context, matrix, _) {
        final children = <Widget>[];
        final zoomedIn =
            matrix.entry(0, 0) >= CityScene.namesScaleFor(viewport, safeTop: safeTop);
        final requests = <LabelRequest>[];
        final timers = <Rect>[];
        // Built once every label knows how much room it got.
        final labelBuilders = <Widget? Function(LabelPlacement place)>[];

        for (final slot in CityLayout.byDepth) {
          final building = slot.isReserved
              ? null
              : slot.isPlot
                  ? city.buildingOnPlot(slot.plot!)
                  : city.buildingOfType(slot.type!);
          final action = building == null ? null : city.actionFor(building.id);

          final String label;
          final bool locked;
          final int? level;

          if (slot.isReserved) {
            label = s.get('coming_soon');
            locked = true;
            level = null;
          } else if (building != null) {
            label = s.building(building.type);
            locked = false;
            level = building.level;
          } else if (slot.isPlot) {
            final plotInfo =
                city.plots.where((p) => p.plot == slot.plot).firstOrNull;
            final opensAt = plotInfo?.opensAtPalace ?? 99;
            locked = city.palaceLevel < opensAt;
            label = locked
                ? s.opensAtPalace(opensAt)
                : plotInfo?.onlyType != null
                    ? s.building(plotInfo!.onlyType!)
                    : s.emptyPlot;
            level = null;
          } else {
            final unlock = city.entry(slot.type!)?.unlockPalace ?? 99;
            locked = city.palaceLevel < unlock;
            label = locked ? s.opensAtPalace(unlock) : s.building(slot.type!);
            level = null;
          }

          // Right below the building base; on an empty plot, over the painted field.
          final onField = slot.isPlot && building == null;
          var labelPos = MatrixUtils.transformPoint(
            matrix,
            origin + slot.center - Offset(0, onField ? slot.width * 0.22 : 0),
          );
          final isSelected = identical(slot, selected);
          final showName = zoomedIn || isSelected;
          final edge = showName ? 58.0 : 14.0;
          final besideButtons = labelPos.dy >= safeTop - 4 &&
              labelPos.dy <= safeTop + sideMenuHeight;
          // The tapped place keeps its name on screen even near an edge.
          if (isSelected && labelPos.dx >= 0 && labelPos.dx <= viewport.width) {
            labelPos = Offset(
              labelPos.dx
                  .clamp(
                    besideButtons && menuOnLeft ? 122.0 : edge,
                    viewport.width -
                        (besideButtons && !menuOnLeft ? 122.0 : edge),
                  )
                  .toDouble(),
              labelPos.dy,
            );
          }
          const boxWidth = 190.0;
          final badge = _SlotLabel.badgeSize(level: level, locked: locked);
          requests.add(LabelRequest(
            anchor: labelPos + const Offset(0, 1),
            badge: Size.square(badge),
            full: showName
                ? Size(
                    math.min(boxWidth, badge + 21 + nameWidth(label)),
                    math.max(badge, 5 + textScaler.scale(12) * 1.15),
                  )
                : null,
            priority: isSelected
                ? 0
                : slot.isReserved
                    ? 4
                    : level != null
                        ? 1
                        : locked
                            ? 3
                            : 2,
          ));

          final fromMenuSide =
              menuOnLeft ? labelPos.dx : viewport.width - labelPos.dx;
          // The settings pill widens the first row of the column.
          final behindSideButtons = besideButtons &&
              fromMenuSide < (labelPos.dy <= safeTop + 34 ? 130 : 82);
          final labelVisible = !behindSideButtons &&
              labelPos.dy >= safeTop &&
              labelPos.dy <= safeBottom - 24 &&
              labelPos.dx >= edge &&
              labelPos.dx <= viewport.width - edge;

          final labelTop = labelPos.dy + 1;
          labelBuilders.add((place) {
            if (!labelVisible || place.display == LabelDisplay.hidden) {
              return null;
            }
            return Positioned(
              left: labelPos.dx - boxWidth / 2,
              top: labelTop + place.dy,
              width: boxWidth,
              child: Align(
                alignment: Alignment.topCenter,
                child: Semantics(
                  button: true,
                  label: level == null ? label : '$label $level',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: () => onTapSlot(slot),
                    child: _SlotLabel(
                      level: level,
                      locked: locked,
                      name: place.display == LabelDisplay.full ? label : null,
                    ),
                  ),
                ),
              ),
            );
          });

          if (action != null) {
            final timerPos = MatrixUtils.transformPoint(
              matrix,
              origin +
                  Offset(slot.center.dx, slot.center.dy - slot.width * 0.62),
            );
            final timerVisible = timerPos.dy >= safeTop &&
                timerPos.dy <= safeBottom &&
                timerPos.dx >= -20 &&
                timerPos.dx <= viewport.width + 20;

            const timerWidth = 116.0;
            timers.add(Rect.fromLTWH(timerPos.dx - timerWidth / 2,
                timerPos.dy - 12, timerWidth, 22));
            if (timerVisible) {
              final left = action.leftAt(now);
              children.add(
                Positioned(
                  left: timerPos.dx - timerWidth / 2,
                  top: timerPos.dy - 12,
                  width: timerWidth,
                  child: GestureDetector(
                    onTap: () => onTapSlot(slot),
                    child: _TimerBubble(
                      progress: action.progressAt(now),
                      text: s.formatClock(left),
                    ),
                  ),
                ),
              );
            }
          } else if (ready.contains(building?.type)) {
            final chipPos = MatrixUtils.transformPoint(
              matrix,
              origin +
                  Offset(slot.center.dx, slot.center.dy - slot.width * 0.62),
            );
            final chipFromMenu =
                menuOnLeft ? chipPos.dx : viewport.width - chipPos.dx;
            final chipVisible = chipPos.dy >= safeTop &&
                chipPos.dy <= safeBottom &&
                chipPos.dx >= -20 &&
                chipPos.dx <= viewport.width + 20 &&
                !(chipPos.dy <= safeTop + sideMenuHeight && chipFromMenu < 90);
            const chipWidth = 72.0;
            if (chipVisible) {
              timers.add(Rect.fromLTWH(
                  chipPos.dx - chipWidth / 2, chipPos.dy - 12, chipWidth, 22));
              children.add(
                Positioned(
                  left: chipPos.dx - chipWidth / 2,
                  top: chipPos.dy - 12,
                  width: chipWidth,
                  child: Center(
                    child: GestureDetector(
                      onTap: () => onTapSlot(slot),
                      child: _ReadyChip(text: s.readyBadge),
                    ),
                  ),
                ),
              );
            }
          }
        }

        final guided = GuideStep.of(city)?.building;
        final guidedSlot = guided == null
            ? null
            : CityLayout.slots.where((s) => s.type == guided).firstOrNull;
        if (guidedSlot != null) {
          children.addAll(_guideMarks(matrix, guidedSlot, menuOnLeft));
        }

        final places = layoutLabels(requests, obstacles: timers);
        final labels = <Widget>[
          for (final (i, build) in labelBuilders.indexed)
            if (build(places[i]) case final label?) label,
        ];

        return Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            clipBehavior: Clip.none,
            children: [...labels, ...children],
          ),
        );
      },
    );
  }
}

/// Round badge (level, lock or plus) with the name beside it only when [name] is given.
class _SlotLabel extends StatelessWidget {
  const _SlotLabel({required this.level, required this.locked, this.name});

  final int? level;
  final bool locked;
  final String? name;

  static const nameStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    height: 1.15,
  );

  static double badgeSize({required int? level, required bool locked}) =>
      level != null ? 22.0 : (locked ? 16.0 : 20.0);

  @override
  Widget build(BuildContext context) {
    final size = badgeSize(level: level, locked: locked);
    final accent = locked ? Colors.white54 : AppTheme.gold;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                colors: [Color(0xFF3A4A66), Color(0xFF1C2433)],
              ),
              border: Border.all(color: accent, width: locked ? 1 : 1.8),
              boxShadow: const [
                BoxShadow(
                  color: Color(0xAA000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: level != null
                ? Text(
                    '$level',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      height: 1.0,
                    ),
                  )
                : Icon(
                    locked ? Icons.lock : Icons.add,
                    size: locked ? 9 : 14,
                    color: locked ? Colors.white70 : AppTheme.gold,
                  ),
          ),
          if (name != null) ...[
            const SizedBox(width: 4),
            Flexible(
              child: Container(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 7,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xCC0E1824),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: locked ? Colors.white24 : const Color(0x66D9A441),
                    width: 0.8,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x88000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  name!,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: nameStyle.copyWith(
                    color: locked
                        ? Colors.white70
                        : (level == null ? AppTheme.gold : AppTheme.ivory),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TimerBubble extends StatelessWidget {
  const _TimerBubble({
    required this.progress,
    required this.text,
  });

  final double progress;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 116,
      height: 22,
      decoration: BoxDecoration(
        color: const Color(0xE60E1824),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppTheme.gold, width: 1.3),
        boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 4)],
      ),
      child: Stack(
        children: [
          FractionallySizedBox(
            widthFactor: progress.clamp(0.06, 1.0),
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF3F8F4A), Color(0xFF7CC46F)],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.hourglass_bottom,
                      size: 13,
                      color: AppTheme.gold,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      text,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Placeholder ground until `assets/city/ground.png` exists: grass, cliffs, a river with
/// a waterfall, the diamond walls, paved terraces, gardens and pools. Drawn once.
class GroundPainter extends CustomPainter {
  const GroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final c = CityLayout.center;
    const hw = CityLayout.wallHalfWidth;
    const hh = CityLayout.wallHalfHeight;

    // Grass with light patches.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, .1),
          radius: .9,
          colors: [Color(0xFF7E9A4A), Color(0xFF5F7E38), Color(0xFF465F2A)],
        ).createShader(Offset.zero & size),
    );
    final rnd = math.Random(7);
    for (var k = 0; k < 160; k++) {
      final p = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
      canvas.drawOval(
        Rect.fromCenter(
            center: p,
            width: 60 + rnd.nextDouble() * 120,
            height: 24 + rnd.nextDouble() * 40),
        Paint()
          ..color = (rnd.nextBool()
              ? const Color(0x1AFFFFFF)
              : const Color(0x14000000)),
      );
    }

    // Cliffs on the top corners, with a waterfall on the right.
    final rock = Paint()..color = const Color(0xFF8A7458);
    final rockDark = Paint()..color = const Color(0xFF6B5841);
    canvas.drawPath(
        Path()
          ..addPolygon([
            const Offset(0, 0),
            Offset(w * .3, 0),
            Offset(w * .2, h * .12),
            Offset(w * .08, h * .2),
            Offset(0, h * .26)
          ], true),
        rock);
    canvas.drawPath(
        Path()
          ..addPolygon([
            Offset(w * .65, 0),
            Offset(w, 0),
            Offset(w, h * .3),
            Offset(w * .88, h * .2),
            Offset(w * .76, h * .1)
          ], true),
        rock);
    canvas.drawPath(
        Path()
          ..addPolygon([
            Offset(w * .05, h * .17),
            Offset(w * .2, h * .12),
            Offset(w * .08, h * .2)
          ], true),
        rockDark);
    canvas.drawPath(
        Path()
          ..addPolygon([
            Offset(w * .78, h * .1),
            Offset(w * .88, h * .2),
            Offset(w * .95, h * .22)
          ], true),
        rockDark);

    // River: from the waterfall down the right side and across the bottom.
    final river = Path()
      ..moveTo(w * .86, h * .14)
      ..cubicTo(w * .96, h * .35, w * .98, h * .55, w * .9, h * .75)
      ..cubicTo(w * .8, h * .95, w * .5, h * 1.0, w * .2, h * .97)
      ..lineTo(0, h * .96);
    canvas.drawPath(
      river,
      Paint()
        ..color = const Color(0xFF2F7FA0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 110
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      river,
      Paint()
        ..color = const Color(0x5590D4EA)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 40
        ..strokeCap = StrokeCap.round,
    );
    for (var k = 0; k < 6; k++) {
      final x = w * .83 + k * 14;
      canvas.drawLine(
        Offset(x, h * .03),
        Offset(x + 4, h * .15),
        Paint()
          ..color = const Color(0xCCE6F6FF)
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round,
      );
    }

    // City terrace inside the walls.
    Path diamond(double sx, double sy) => Path()
      ..moveTo(c.dx, c.dy - sy)
      ..lineTo(c.dx + sx, c.dy)
      ..lineTo(c.dx, c.dy + sy)
      ..lineTo(c.dx - sx, c.dy)
      ..close();

    canvas.drawPath(diamond(hw + 30, hh + 22).shift(const Offset(0, 26)),
        Paint()..color = const Color(0x55000000));
    canvas.drawPath(diamond(hw, hh), Paint()..color = const Color(0xFFE0CFA9));

    // Paving grid along the isometric axes.
    canvas.save();
    canvas.clipPath(diamond(hw, hh));
    final grid = Paint()
      ..color = const Color(0x22000000)
      ..strokeWidth = 2;
    for (var k = -12; k <= 12; k++) {
      final a = c + Offset(k * 120.0, k * 60.0);
      final b = c + Offset(k * 120.0, -k * 60.0);
      canvas.drawLine(
          a + const Offset(-1600, 800), a + const Offset(1600, -800), grid);
      canvas.drawLine(
          b + const Offset(-1600, -800), b + const Offset(1600, 800), grid);
    }

    // Gardens and a long pool from the gate to the palace.
    final garden = Paint()..color = const Color(0xFF6E9446);
    for (final (i, j) in const [
      (-1.0, 1.0),
      (1.0, -1.0),
      (-3.0, 1.0),
      (1.0, -3.0),
      (3.0, -1.0),
      (-1.0, 3.0),
      (-3.0, -1.0),
      (-1.0, -3.0)
    ]) {
      final p = CityLayout.iso(i, j);
      canvas.drawPath(
        Path()
          ..moveTo(p.dx, p.dy - 40)
          ..lineTo(p.dx + 80, p.dy)
          ..lineTo(p.dx, p.dy + 40)
          ..lineTo(p.dx - 80, p.dy)
          ..close(),
        garden,
      );
    }
    final poolTop = CityLayout.iso(1.4, 1.4);
    final poolBottom = CityLayout.iso(3.8, 3.8);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTRB(
              poolTop.dx - 34, poolTop.dy, poolBottom.dx + 34, poolBottom.dy),
          const Radius.circular(12)),
      Paint()..color = const Color(0xFFF3EBDD),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTRB(poolTop.dx - 24, poolTop.dy + 10, poolBottom.dx + 24,
              poolBottom.dy - 10),
          const Radius.circular(8)),
      Paint()..color = const Color(0xFF3C8FB0),
    );
    canvas.restore();

    // Walls with towers on the corners and along the sides.
    final wallFace = Paint()
      ..color = const Color(0xFFC9A66F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 30
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      diamond(hw, hh).shift(const Offset(0, 10)),
      Paint()
        ..color = const Color(0xFF9C7C4C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 30,
    );
    canvas.drawPath(diamond(hw, hh), wallFace);
    final towerTop = Paint()..color = const Color(0xFFE0C38F);
    final towerSide = Paint()..color = const Color(0xFF9C7C4C);
    for (var t = 0.0; t < 1.0; t += 0.125) {
      for (final (from, to) in [
        (Offset(c.dx, c.dy - hh), Offset(c.dx + hw, c.dy)),
        (Offset(c.dx + hw, c.dy), Offset(c.dx, c.dy + hh)),
        (Offset(c.dx, c.dy + hh), Offset(c.dx - hw, c.dy)),
        (Offset(c.dx - hw, c.dy), Offset(c.dx, c.dy - hh)),
      ]) {
        final p = Offset.lerp(from, to, t)!;
        canvas.drawRect(
            Rect.fromCenter(
                center: p + const Offset(0, 12), width: 44, height: 30),
            towerSide);
        canvas.drawRect(
            Rect.fromCenter(center: p, width: 44, height: 30), towerTop);
      }
    }

    // Road from the gate down to the fields.
    final gate = CityLayout.iso(5.15, 5.15);
    canvas.drawRect(
        Rect.fromLTRB(gate.dx - 46, gate.dy + 30, gate.dx + 46, h * .95),
        Paint()..color = const Color(0xFFC8AE80));

    // Palms around the walls.
    for (final p in [
      Offset(c.dx - hw - 40, c.dy + 40),
      Offset(c.dx + hw + 30, c.dy + 30),
      Offset(c.dx - 620, c.dy - 520),
      Offset(c.dx + 640, c.dy - 500),
      Offset(c.dx - 120, h * .9),
      Offset(c.dx + 140, h * .9),
    ]) {
      _palm(canvas, p);
    }
  }

  void _palm(Canvas canvas, Offset base) {
    final top = base.translate(4, -70);
    canvas.drawOval(Rect.fromCenter(center: base, width: 60, height: 18),
        Paint()..color = const Color(0x33000000));
    canvas.drawLine(
      base,
      top,
      Paint()
        ..color = const Color(0xFF7A5230)
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round,
    );
    final leaf = Paint()
      ..color = const Color(0xFF3E7A3A)
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 7; i++) {
      final a = i * math.pi * 2 / 7;
      canvas.drawLine(
          top, top.translate(42 * math.cos(a), 22 * math.sin(a) + 10), leaf);
    }
  }

  @override
  bool shouldRepaint(GroundPainter oldDelegate) => false;
}

/// Lightweight ambient life over the valley: fluttering flags on Palace & Wall,
/// soft smoke from Forge & Barracks, fountain & river glints, drifting cloud shadows,
/// and brief golden upgrade glow.
class _AmbientPainter extends CustomPainter {
  const _AmbientPainter({
    required this.t,
    this.reducedMotion = false,
    this.upgradeGlowCenter,
    this.upgradeGlowProgress = 0.0,
  });

  final double t;
  final bool reducedMotion;
  final Offset? upgradeGlowCenter;
  final double upgradeGlowProgress;

  static const double _oy = CityLayout.groundTopWorld;

  static const _waterPoints = [
    // Courtyard fountain glints
    Offset(1432, 845 + _oy),
    Offset(1448, 860 + _oy),
    Offset(1466, 852 + _oy),
    Offset(1442, 875 + _oy),
    // River & waterfall glints
    Offset(1290, 115 + _oy),
    Offset(1270, 195 + _oy),
    Offset(1210, 265 + _oy),
    Offset(175, 1120 + _oy),
    Offset(265, 1200 + _oy),
    Offset(295, 1330 + _oy),
    Offset(385, 1465 + _oy),
    Offset(520, 1590 + _oy),
    Offset(1715, 1165 + _oy),
    Offset(1815, 1290 + _oy),
  ];

  // Palace & City Wall/Gate banner poles (world coordinates)
  static const _flagPoles = [
    Offset(1355, 145 + _oy), // Palace left turret
    Offset(1545, 145 + _oy), // Palace right turret
    Offset(1325, 650 + _oy), // Wall gate left
    Offset(1565, 650 + _oy), // Wall gate right
  ];

  // Forge & Barracks chimney origins (world coordinates)
  static const _smokeOrigins = [
    Offset(1260, 540 + _oy), // Forge
    Offset(788, 520 + _oy), // Barracks
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (reducedMotion) return;

    final w = size.width;

    // 1. Soft drifting cloud shadows.
    final cloudPaint = Paint()..color = const Color(0x0E0E1824);
    for (var i = 0; i < 3; i++) {
      final phase = (t + i * 0.33) % 1.0;
      final cx = -280 + phase * (w + 560);
      final cy = _oy + 280.0 + i * 420.0 + math.sin(phase * math.pi * 2) * 35;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, cy), width: 420, height: 150),
        cloudPaint,
      );
    }

    // 2. Subtle sparkling glints on the courtyard fountain and river.
    for (var i = 0; i < _waterPoints.length; i++) {
      final pulse = 0.5 + 0.5 * math.sin((t * 14 + i * 0.85) * math.pi * 2);
      final alpha = (pulse * pulse * 170).round();
      if (alpha < 18) continue;
      final p = _waterPoints[i];
      canvas.drawCircle(
        p,
        3.5 + pulse * 4.5,
        Paint()..color = Color.fromARGB(alpha, 235, 252, 255),
      );
    }

    // 3. Fluttering banners on Palace & Wall.
    final polePaint = Paint()
      ..color = const Color(0xCC5C3D1E)
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    final flagPaint = Paint()..color = const Color(0xD9B83227);
    final trimPaint = Paint()
      ..color = const Color(0xE6F3CF7A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (var i = 0; i < _flagPoles.length; i++) {
      final base = _flagPoles[i];
      final top = base - const Offset(0, 42);
      canvas.drawLine(base, top, polePaint);
      final wave = math.sin((t * 18 + i * 0.6) * math.pi * 2) * 6.5;
      final path = Path()
        ..moveTo(top.dx, top.dy + 2)
        ..quadraticBezierTo(top.dx + 16, top.dy - 4 + wave, top.dx + 32,
            top.dy + 4 - wave * 0.6)
        ..lineTo(top.dx + 26, top.dy + 14 - wave * 0.4)
        ..quadraticBezierTo(
            top.dx + 14, top.dy + 12 + wave * 0.7, top.dx, top.dy + 18)
        ..close();
      canvas.drawPath(path, flagPaint);
      canvas.drawPath(path, trimPaint);
    }

    // 4. Soft chimney smoke rising from Forge & Barracks.
    for (var i = 0; i < _smokeOrigins.length; i++) {
      final origin = _smokeOrigins[i];
      for (var p = 0; p < 3; p++) {
        final life = (t * 4.5 + p / 3.0 + i * 0.4) % 1.0;
        final driftX = math.sin(life * math.pi * 2 + i) * 14.0 + life * 24.0;
        final riseY = life * 88.0;
        final radius = 9.0 + life * 18.0;
        final alpha = ((1.0 - life) * 78).round().clamp(0, 255);
        canvas.drawCircle(
          origin + Offset(driftX, -riseY),
          radius,
          Paint()..color = Color.fromARGB(alpha, 232, 228, 220),
        );
      }
    }

    // 5. Brief golden radial glow over a newly upgraded building.
    if (upgradeGlowCenter != null &&
        upgradeGlowProgress > 0.0 &&
        upgradeGlowProgress < 1.0) {
      final eased = Curves.easeOutCubic.transform(upgradeGlowProgress);
      final r = 70.0 + eased * 130.0;
      final alpha = ((1.0 - upgradeGlowProgress) * 190).round().clamp(0, 255);
      final glowPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            Color.fromARGB(alpha, 255, 228, 130),
            Color.fromARGB((alpha * 0.45).round(), 217, 164, 65),
            const Color(0x00D9A441),
          ],
        ).createShader(Rect.fromCircle(center: upgradeGlowCenter!, radius: r));
      canvas.drawCircle(upgradeGlowCenter!, r, glowPaint);
    }
  }

  @override
  bool shouldRepaint(_AmbientPainter old) =>
      old.t != t ||
      old.reducedMotion != reducedMotion ||
      old.upgradeGlowProgress != upgradeGlowProgress ||
      old.upgradeGlowCenter != upgradeGlowCenter;
}
