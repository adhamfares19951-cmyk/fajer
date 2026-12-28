import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/city_badges.dart';
import '../data/guide_step.dart';
import 'city_label_layout.dart';
import 'city_scene.dart';
import 'guide_spotlight.dart';

/// Single switch controlling the new isometric city view (`city_iso`) vs legacy ground.
/// Keep `CityLayout` and old assets intact until approved on emulator.
const bool kUseIsometricCity = true;

/// Returns the active slot list used by `CityPage` navigation & "Go" buttons.
List<CitySlot> get activeCitySlots =>
    kUseIsometricCity ? CityIsoLayout.slots : CityLayout.slots;

/// Exact geometry for `assets/city_iso/city_world.webp` (1448×1873).
class CityIsoLayout {
  const CityIsoLayout._();

  static const worldAsset = 'assets/city_iso/city_world.webp';
  static const world = Size(1448, 1873);

  static const double spriteSourceSize = 1200.0;
  static const double standardScale = 0.2033;
  static const Offset standardAnchor = Offset(600, 714);
  static const double palaceScale = 0.341;
  static const Offset palaceAnchor = Offset(600, 720);

  static const Size standardDiamond = Size(200, 100);
  static const Size palaceDiamond = Size(340, 170);

  /// Sprite asset path for an active building type (`barracks` reuses `infantry_camp`).
  static String spriteAsset(String type) {
    final file = type == 'barracks' ? 'infantry_camp' : type;
    return 'assets/city_iso/$file.webp';
  }

  static double scaleFor(String? type) =>
      type == 'palace' ? palaceScale : standardScale;

  static Offset anchorFor(String? type) =>
      type == 'palace' ? palaceAnchor : standardAnchor;

  static double drawSizeFor(String? type) =>
      spriteSourceSize * scaleFor(type);

  static Rect spriteRect(CitySlot slot) {
    final scale = scaleFor(slot.type);
    final anchor = anchorFor(slot.type);
    final size = spriteSourceSize * scale;
    return Rect.fromLTWH(
      slot.center.dx - anchor.dx * scale,
      slot.center.dy - anchor.dy * scale,
      size,
      size,
    );
  }

  static Size diamondFor(CitySlot slot) =>
      slot.type == 'palace' ? palaceDiamond : standardDiamond;

  /// True when [worldPoint] lies inside the slot's isometric base diamond.
  static bool hitDiamond(CitySlot slot, Offset worldPoint) {
    final d = diamondFor(slot);
    final dx = (worldPoint.dx - slot.center.dx).abs() / (d.width / 2);
    final dy = (worldPoint.dy - slot.center.dy).abs() / (d.height / 2);
    return (dx + dy) <= 1.0;
  }

  /// Active building & plot slots (rendered & tappable).
  static final List<CitySlot> slots = [
    // Inside wall — active buildings (11)
    const CitySlot.inside('palace', Offset(724, 229), 340),
    const CitySlot.inside('house_of_wisdom', Offset(991, 385), 200),
    const CitySlot.inside('embassy', Offset(874, 443), 200),
    const CitySlot.inside('hospital', Offset(457, 385), 200),
    const CitySlot.inside('hero_hall', Offset(574, 443), 200),
    const CitySlot.inside('market', Offset(724, 513), 200),
    // Barracks uses infantry_camp artwork until Batch 23 splits the 4 camps.
    const CitySlot.inside('barracks', Offset(296, 520), 200),
    const CitySlot.inside('drill_ground', Offset(424, 701), 200),
    const CitySlot.inside('forge', Offset(1152, 520), 200),
    const CitySlot.inside('warehouse', Offset(1036, 578), 200),
    const CitySlot.inside('mews', Offset(1269, 578), 200),
    // Painted into ground — tap zone + badge only (2)
    const CitySlot.inside('watchtower', Offset(902, 873), 200, badgeOnly: true),
    const CitySlot.inside('wall', Offset(724, 962), 200, badgeOnly: true),
    // Outer resource plots 1..9 (Plot 9 dedicated to iron_mine)
    const CitySlot.plot(1, Offset(346, 1102), 200),
    const CitySlot.plot(2, Offset(567, 1196), 200),
    const CitySlot.plot(3, Offset(346, 1290), 200),
    const CitySlot.plot(4, Offset(567, 1385), 200),
    const CitySlot.plot(5, Offset(1102, 1102), 200),
    const CitySlot.plot(6, Offset(881, 1196), 200),
    const CitySlot.plot(7, Offset(1102, 1290), 200),
    const CitySlot.plot(8, Offset(881, 1385), 200),
    const CitySlot.plot(9, Offset(1306, 1177), 200),
  ];

  /// Future buildings whose pads stay EMPTY with no sprite and no tap target yet.
  static const Map<String, Offset> inactivePads = {
    'archery_camp': Offset(412, 578),
    'cavalry_camp': Offset(179, 578),
    'siege_workshop': Offset(296, 637),
    'prison': Offset(1152, 637),
    'wish_house': Offset(1024, 701),
  };

  /// All 16 inside building centers (active + future) for geometry verification.
  static Map<String, Offset> get allBuildingCenters => {
        for (final s in slots)
          if (!s.isPlot && !s.badgeOnly && s.type != null)
            s.type == 'barracks' ? 'infantry_camp' : s.type!: s.center,
        ...inactivePads,
      };

  /// Drawing order: top-to-bottom ascending by `center.dy`.
  static final List<CitySlot> byDepth = [...slots]
    ..sort((a, b) => a.center.dy.compareTo(b.center.dy));

  /// Hit-test order: front-most (`highest center.dy`) FIRST.
  static final List<CitySlot> hitOrder = [...byDepth.reversed];
}

/// Downsampled alpha masks for accurate opaque-pixel hit-testing without keeping full
/// 1200×1200 RGBA bitmaps in memory.
class _SpriteAlphaCache {
  _SpriteAlphaCache._();

  static const int _grid = 96;
  static final Map<String, Uint8List> _masks = {};
  static final Set<String> _loading = {};

  static void ensureLoaded(String assetPath) {
    if (_masks.containsKey(assetPath) || _loading.contains(assetPath)) return;
    _loading.add(assetPath);
    unawaited(_decode(assetPath));
  }

  static Future<void> _decode(String assetPath) async {
    try {
      final data = await rootBundle.load(assetPath);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: _grid,
        targetHeight: _grid,
      );
      final frame = await codec.getNextFrame();
      final bytes =
          await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      frame.image.dispose();
      codec.dispose();
      if (bytes == null) return;
      final mask = Uint8List(_grid * _grid);
      for (var i = 0; i < mask.length; i++) {
        mask[i] = bytes.getUint8(i * 4 + 3);
      }
      _masks[assetPath] = mask;
    } catch (_) {
      // Missing/invalid image: diamond hit-test still handles taps safely.
    } finally {
      _loading.remove(assetPath);
    }
  }

  static bool isOpaque(String assetPath, Rect spriteRect, Offset worldPoint) {
    if (!spriteRect.contains(worldPoint)) return false;
    final mask = _masks[assetPath];
    if (mask == null) return false;
    final u = ((worldPoint.dx - spriteRect.left) / spriteRect.width)
        .clamp(0.0, 0.9999);
    final v = ((worldPoint.dy - spriteRect.top) / spriteRect.height)
        .clamp(0.0, 0.9999);
    final x = (u * _grid).floor();
    final y = (v * _grid).floor();
    return mask[y * _grid + x] > 40;
  }
}

/// Isometric City View using `assets/city_iso/city_world.webp` (1448×1873).
class CityIsoScene extends StatefulWidget {
  const CityIsoScene({
    super.key,
    required this.state,
    required this.onTapSlot,
    this.sideMenuOpen = true,
  });

  final CityState state;
  final bool sideMenuOpen;
  final void Function(CitySlot slot) onTapSlot;

  /// Widest zoom: always fills the entire viewport with ZERO empty space outside ground.
  static double minScaleFor(Size viewport) => math
      .max(
        viewport.width / CityIsoLayout.world.width,
        viewport.height / CityIsoLayout.world.height,
      )
      .clamp(0.1, 2.0)
      .toDouble();

  static const double maxScale = 1.8;

  /// Opening zoom: closer on the Palace and surrounding plaza (~4–6 buildings visible).
  static double startScaleFor(Size viewport) {
    final widest = minScaleFor(viewport);
    return math.max(widest * 1.85, viewport.width / 760.0)
        .clamp(widest, maxScale)
        .toDouble();
  }

  /// Resolves the topmost tapped slot at [worldPoint] using diamond then alpha-mask hit-test.
  static CitySlot? hitTest(City city, Offset worldPoint) {
    // 1) Diamond hit-test in reverse depth order (front-most wins).
    for (final slot in CityIsoLayout.hitOrder) {
      if (CityIsoLayout.hitDiamond(slot, worldPoint)) {
        return slot;
      }
    }
    // 2) Opaque-pixel hit-test for built sprites (front-most wins).
    for (final slot in CityIsoLayout.hitOrder) {
      if (slot.badgeOnly) continue;
      final building = slot.isPlot
          ? city.buildingOnPlot(slot.plot!)
          : city.buildingOfType(slot.type!);
      if (building == null) continue;
      final path = CityIsoLayout.spriteAsset(building.type);
      if (_SpriteAlphaCache.isOpaque(
          path, CityIsoLayout.spriteRect(slot), worldPoint)) {
        return slot;
      }
    }
    return null;
  }

  @override
  State<CityIsoScene> createState() => _CityIsoSceneState();
}

class _CityIsoSceneState extends State<CityIsoScene>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final _controller = TransformationController();
  late final AnimationController _ambient = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 28),
  );
  Size? _viewport;
  bool _appVisible = true;
  CitySlot? _selected;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GameAudio.instance.addListener(_syncAmbientTicker);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAmbientTicker();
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

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GameAudio.instance.removeListener(_syncAmbientTicker);
    _ambient.dispose();
    _controller.dispose();
    super.dispose();
  }

  Matrix4 _startView(Size viewport, double safeTop) {
    final scale = CityIsoScene.startScaleFor(viewport);
    const focus = Offset(724, 410); // Palace + surrounding inner plaza
    final rawTx = viewport.width / 2 - focus.dx * scale;
    final rawTy = safeTop + 28 - 105 * scale;
    final minTx = viewport.width - CityIsoLayout.world.width * scale;
    final minTy = viewport.height - CityIsoLayout.world.height * scale;
    final tx = rawTx.clamp(math.min(0.0, minTx), 0.0).toDouble();
    final ty = rawTy.clamp(math.min(0.0, minTy), 0.0).toDouble();
    return Matrix4.diagonal3Values(scale, scale, scale)
      ..setEntry(0, 3, tx)
      ..setEntry(1, 3, ty);
  }

  void _handleWorldTap(Offset worldPoint) {
    final city = widget.state.city;
    if (city == null) return;
    final hit = CityIsoScene.hitTest(city, worldPoint);
    if (hit == null) {
      setState(() => _selected = null);
      return;
    }
    _tapSlot(hit);
  }

  void _tapSlot(CitySlot slot) {
    HapticFeedback.selectionClick();
    GameAudio.instance.playSfx(GameSfx.buttonClick);
    setState(() => _selected = slot);
    widget.onTapSlot(slot);
  }

  @override
  Widget build(BuildContext context) {
    final city = widget.state.city;
    if (city == null) return const SizedBox.shrink();
    final padding = MediaQuery.paddingOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        final guideActive = (city.tutorial?['active'] as bool?) ?? false;
        final safeTop = padding.top + (guideActive ? 172.0 : 118.0);
        final safeBottom = viewport.height - padding.bottom - 148.0;

        if (_viewport != viewport) {
          _viewport = viewport;
          final target = _startView(viewport, safeTop);
          _controller.value = target;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _controller.value = target;
          });
        }

        final worldCacheW = (viewport.width * dpr * 1.4).round().clamp(720, 1448);

        return Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Color(0xFF3E4E2B))),
            Positioned.fill(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: InteractiveViewer(
                  transformationController: _controller,
                  constrained: false,
                  minScale: CityIsoScene.minScaleFor(viewport),
                  maxScale: CityIsoScene.maxScale,
                  child: SizedBox.fromSize(
                    size: CityIsoLayout.world,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) =>
                          _handleWorldTap(details.localPosition),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: Image.asset(
                              CityIsoLayout.worldAsset,
                              fit: BoxFit.fill,
                              cacheWidth: worldCacheW,
                              filterQuality: FilterQuality.medium,
                              errorBuilder: (_, __, ___) =>
                                  const ColoredBox(color: Color(0xFF4F5A35)),
                            ),
                          ),
                          for (final slot in CityIsoLayout.byDepth)
                            if (!slot.badgeOnly)
                              _IsoBuildingSprite(
                                slot: slot,
                                city: city,
                                dpr: dpr,
                              ),
                          Positioned.fill(
                            child: IgnorePointer(
                              child: AnimatedBuilder(
                                animation: Listenable.merge(
                                    [_ambient, GameAudio.instance]),
                                builder: (_, __) => CustomPaint(
                                  key: const Key('iso_ambient_painter'),
                                  painter: IsoAmbientPainter(
                                    t: _ambient.value,
                                    reducedMotion:
                                        GameAudio.instance.reducedMotion,
                                    hasForge:
                                        (city.buildingOfType('forge')?.level ??
                                                0) >=
                                            1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: _IsoOverlayLayer(
                controller: _controller,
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

class _IsoBuildingSprite extends StatelessWidget {
  const _IsoBuildingSprite({
    required this.slot,
    required this.city,
    required this.dpr,
  });

  final CitySlot slot;
  final City city;
  final double dpr;

  @override
  Widget build(BuildContext context) {
    final building = slot.isPlot
        ? city.buildingOnPlot(slot.plot!)
        : city.buildingOfType(slot.type!);
    if (building == null) {
      // Unbuilt or locked buildings show empty ground pad only (badge in overlay).
      return const SizedBox.shrink();
    }

    final assetPath = CityIsoLayout.spriteAsset(building.type);
    _SpriteAlphaCache.ensureLoaded(assetPath);
    final rect = CityIsoLayout.spriteRect(slot);
    final maxCacheW = building.type == 'palace' ? 1200 : 800;
    final cacheW = (rect.width * dpr).round().clamp(128, maxCacheW);

    Widget img = Image.asset(
      assetPath,
      fit: BoxFit.contain,
      cacheWidth: cacheW,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );

    if (building.level == 0) {
      img = Opacity(opacity: 0.6, child: img);
    }

    return Positioned.fromRect(
      rect: rect,
      child: IgnorePointer(child: img),
    );
  }
}

class _IsoOverlayLayer extends StatelessWidget {
  const _IsoOverlayLayer({
    required this.controller,
    required this.viewport,
    required this.safeTop,
    required this.safeBottom,
    required this.sideMenuHeight,
    required this.state,
    required this.selected,
    required this.onTapSlot,
  });

  final TransformationController controller;
  final Size viewport;
  final double safeTop;
  final double safeBottom;
  final double sideMenuHeight;
  final CityState state;
  final CitySlot? selected;
  final void Function(CitySlot slot) onTapSlot;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final now = state.now ?? DateTime.now().toUtc();
    final ready = CityBadges.of(city, now, state.canAfford).readyBuildings;
    final menuOnLeft = Directionality.of(context) == TextDirection.rtl;
    final textStyle = DefaultTextStyle.of(context).style.merge(
          const TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, height: 1.1),
        );
    final textScaler = MediaQuery.textScalerOf(context);
    final nameWidths = <String, double>{};

    double nameWidth(String name) => nameWidths.putIfAbsent(name, () {
          final p = TextPainter(
            text: TextSpan(text: name, style: textStyle),
            textDirection: TextDirection.rtl,
            textScaler: textScaler,
            maxLines: 1,
          )..layout();
          final w = p.width;
          p.dispose();
          return w;
        });

    return ValueListenableBuilder<Matrix4>(
      valueListenable: controller,
      builder: (context, matrix, _) {
        final scale = matrix.entry(0, 0);
        final zoomedIn = scale >= CityIsoScene.minScaleFor(viewport) * 1.45;
        final requests = <LabelRequest>[];
        final timers = <Rect>[];
        final builders = <Widget? Function(LabelPlacement)>[];
        final extras = <Widget>[];

        for (final slot in CityIsoLayout.byDepth) {
          final building = slot.isPlot
              ? city.buildingOnPlot(slot.plot!)
              : city.buildingOfType(slot.type!);
          final action = building == null ? null : city.actionFor(building.id);
          final String label;
          final bool locked;
          final int? level;

          if (building != null) {
            label = s.building(building.type);
            locked = false;
            level = building.level;
          } else if (slot.isPlot) {
            final info =
                city.plots.where((p) => p.plot == slot.plot).firstOrNull;
            final opensAt = info?.opensAtPalace ?? 99;
            locked = city.palaceLevel < opensAt;
            label = locked
                ? s.opensAtPalace(opensAt)
                : info?.onlyType != null
                    ? s.building(info!.onlyType!)
                    : s.emptyPlot;
            level = null;
          } else {
            final unlock = city.entry(slot.type!)?.unlockPalace ?? 99;
            locked = city.palaceLevel < unlock;
            label = locked ? s.opensAtPalace(unlock) : s.building(slot.type!);
            level = null;
          }

          final anchorOffset = building != null
              ? (slot.type == 'palace'
                  ? const Offset(0, 26)
                  : const Offset(0, -42))
              : Offset.zero;
          final pos =
              MatrixUtils.transformPoint(matrix, slot.center + anchorOffset);
          final isSelected = identical(slot, selected);
          final showName = zoomedIn || isSelected;
          final badge = level != null ? 20.0 : (locked ? 16.0 : 18.0);
          const boxW = 160.0;

          requests.add(LabelRequest(
            anchor: pos,
            badge: Size.square(badge),
            full: showName
                ? Size(
                    math.min(boxW, badge + 18 + nameWidth(label)),
                    math.max(badge, 4 + textScaler.scale(11) * 1.15),
                  )
                : null,
            priority: isSelected ? 0 : (level != null ? 1 : (locked ? 3 : 2)),
          ));

          final fromMenuSide = menuOnLeft ? pos.dx : viewport.width - pos.dx;
          final behindSide = pos.dy >= safeTop - 4 &&
              pos.dy <= safeTop + sideMenuHeight &&
              fromMenuSide < (pos.dy <= safeTop + 34 ? 124 : 78);
          final visible = !behindSide &&
              pos.dy >= safeTop &&
              pos.dy <= safeBottom &&
              pos.dx >= 18 &&
              pos.dx <= viewport.width - 18;

          builders.add((place) {
            if (!visible || place.display == LabelDisplay.hidden) return null;
            final showFull = place.display == LabelDisplay.full && showName;
            return Positioned(
              left: pos.dx - boxW / 2,
              top: pos.dy + place.dy,
              width: boxW,
              child: Align(
                alignment: Alignment.topCenter,
                child: GestureDetector(
                  onTap: () => onTapSlot(slot),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: badge,
                        height: badge,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xE81C2433),
                          border: Border.all(
                            color: locked ? Colors.white54 : AppTheme.gold,
                            width: 1.4,
                          ),
                        ),
                        child: level != null
                            ? Text(
                                '$level',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              )
                            : Icon(
                                locked ? Icons.lock : Icons.add,
                                size: locked ? 9 : 12,
                                color: locked ? Colors.white70 : AppTheme.gold,
                              ),
                      ),
                      if (showFull) ...[
                        const SizedBox(width: 3),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: const Color(0xCC0E1824),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: locked
                                    ? Colors.white24
                                    : const Color(0x66D9A441),
                                width: 0.7,
                              ),
                            ),
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textStyle.copyWith(
                                color: locked
                                    ? Colors.white70
                                    : (level == null
                                        ? AppTheme.gold
                                        : AppTheme.ivory),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          });

          if (action != null && visible) {
            final tPos = pos - const Offset(0, 24);
            final left = action.leftAt(now);
            timers.add(Rect.fromCenter(center: tPos, width: 104, height: 20));
            extras.add(
              Positioned(
                left: tPos.dx - 52,
                top: tPos.dy - 10,
                width: 104,
                child: GestureDetector(
                  onTap: () => onTapSlot(slot),
                  child: Container(
                    height: 20,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xE60E1824),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.gold, width: 1.1),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        s.formatClock(left),
                        textDirection:
                            left.inHours < 24 ? TextDirection.ltr : null,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          } else if (building != null &&
              ready.contains(building.type) &&
              visible) {
            final rPos = pos - const Offset(0, 22);
            timers.add(Rect.fromCenter(center: rPos, width: 58, height: 18));
            extras.add(
              Positioned(
                left: rPos.dx - 29,
                top: rPos.dy - 9,
                width: 58,
                child: GestureDetector(
                  onTap: () => onTapSlot(slot),
                  child: Container(
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xF02F7D3B),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: const Color(0xFFBFF0C4)),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        s.readyBadge,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
        }

        // Guide arrow pointing to current tutorial target building.
        final guided = GuideStep.of(city)?.building;
        final guidedSlot = guided == null
            ? null
            : CityIsoLayout.slots.where((s) => s.type == guided).firstOrNull;
        if (guidedSlot != null) {
          final base = MatrixUtils.transformPoint(matrix, guidedSlot.center);
          final at = Offset(
            base.dx.clamp(30, viewport.width - 30).toDouble(),
            (base.dy - 88).clamp(safeTop + 24, safeBottom - 24).toDouble(),
          );
          extras.add(
            Positioned(
              key: const Key('guide_building_arrow'),
              left: at.dx - 24,
              top: at.dy - 24,
              width: 48,
              height: 48,
              child: GestureDetector(
                onTap: () => onTapSlot(guidedSlot),
                child: const Center(child: BouncingGuideArrow(angle: 0)),
              ),
            ),
          );
        }

        final places = layoutLabels(requests, obstacles: timers);
        final labels = <Widget>[
          for (final (i, build) in builders.indexed)
            if (build(places[i]) case final w?) w,
        ];

        return Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(clipBehavior: Clip.none, children: [...labels, ...extras]),
        );
      },
    );
  }
}

/// Lightweight ambient effects on `city_world.webp` (1448×1873):
/// forge chimney smoke (only when forge level >= 1), waterfall/fountain/river glints, and tiny walking villagers.
class IsoAmbientPainter extends CustomPainter {
  const IsoAmbientPainter({
    required this.t,
    this.reducedMotion = false,
    this.hasForge = false,
  });

  final double t;
  final bool reducedMotion;
  final bool hasForge;

  static const _waterShimmer = [
    // Waterfall (top-left)
    Offset(180, 290),
    Offset(195, 345),
    Offset(205, 405),
    // Courtyard fountain & twin pools
    Offset(724, 712),
    Offset(610, 560),
    Offset(838, 560),
    // Southern river
    Offset(320, 1595),
    Offset(540, 1625),
    Offset(910, 1620),
    Offset(1150, 1600),
  ];

  // Forge chimney smoke origin (near forge at 1152, 520)
  static const _forgeSmoke = Offset(1192, 430);

  @override
  void paint(Canvas canvas, Size size) {
    if (reducedMotion) return;

    // 1. Water & waterfall shimmer
    for (var i = 0; i < _waterShimmer.length; i++) {
      final pulse = 0.5 + 0.5 * math.sin((t * 16 + i * 0.9) * math.pi * 2);
      final alpha = (pulse * pulse * 170).round();
      if (alpha < 20) continue;
      canvas.drawCircle(
        _waterShimmer[i],
        2.5 + pulse * 3.0,
        Paint()..color = Color.fromARGB(alpha, 235, 252, 255),
      );
    }

    // 2. Soft forge chimney smoke puffs (only when forge is built, level >= 1)
    if (hasForge) {
      for (var p = 0; p < 3; p++) {
        final life = (t * 4.0 + p / 3.0) % 1.0;
        final dx = math.sin(life * math.pi * 2) * 8.0 + life * 16.0;
        final dy = -life * 52.0;
        final r = 5.0 + life * 10.0;
        final alpha = ((1.0 - life) * 82).round().clamp(0, 255);
        canvas.drawCircle(
          _forgeSmoke + Offset(dx, dy),
          r,
          Paint()..color = Color.fromARGB(alpha, 235, 230, 220),
        );
      }
    }

    // 3. Tiny villagers walking gently along the central road & plaza
    final dotPaint = Paint()..color = const Color(0xCC3C2A1A);
    final robeColors = const [
      Color(0xFFD9C7A3),
      Color(0xFFB55A44),
      Color(0xFF4F7EA0),
      Color(0xFF7D9A55),
    ];
    for (var i = 0; i < 4; i++) {
      final phase = (t * (1.2 + i * 0.15) + i * 0.25) % 1.0;
      final y = 980.0 + phase * 420.0;
      final x = 724.0 + (i.isEven ? -12.0 : 12.0) + math.sin(phase * 12) * 4.0;
      canvas.drawCircle(Offset(x, y), 2.4, Paint()..color = robeColors[i]);
      canvas.drawCircle(Offset(x, y - 3.0), 1.6, dotPaint);
    }
  }

  @override
  bool shouldRepaint(IsoAmbientPainter old) =>
      old.t != t ||
      old.reducedMotion != reducedMotion ||
      old.hasForge != hasForge;
}
