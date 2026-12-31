import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/art/game_art.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/widgets/game_asset_image.dart';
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
  static String spriteAsset(
    String type, {
    int level = 1,
    bool constructingNew = false,
    String? castleSkin,
  }) {
    if (constructingNew) return GameArt.constructionSite;
    if (type == 'palace') {
      return GameArt.palaceByLevel(level, castleSkin: castleSkin);
    }
    final file = type == 'barracks' ? 'infantry_camp' : type;
    return 'assets/city_iso/$file.webp';
  }

  static double scaleFor(String? type) =>
      type == 'palace' ? palaceScale : standardScale;

  static Offset anchorFor(String? type) =>
      type == 'palace' ? palaceAnchor : standardAnchor;

  static double drawSizeFor(String? type) => spriteSourceSize * scaleFor(type);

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

  /// Where the palace's roof starts inside the world (its art has empty rows above it).
  static final double palaceTop = 229 - (720 - 143) * palaceScale;

  /// Active building & plot slots (rendered & tappable).
  static final List<CitySlot> slots = [
    // Inside wall — active buildings (14: includes all 4 Batch 23 military camps)
    const CitySlot.inside('palace', Offset(724, 229), 340),
    const CitySlot.inside('house_of_wisdom', Offset(991, 385), 200),
    const CitySlot.inside('embassy', Offset(874, 443), 200),
    const CitySlot.inside('hospital', Offset(457, 385), 200),
    const CitySlot.inside('hero_hall', Offset(574, 443), 200),
    const CitySlot.inside('market', Offset(724, 513), 200),
    const CitySlot.inside('infantry_camp', Offset(296, 520), 200),
    const CitySlot.inside('archery_camp', Offset(412, 578), 200),
    const CitySlot.inside('cavalry_camp', Offset(179, 578), 200),
    const CitySlot.inside('siege_workshop', Offset(296, 637), 200),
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

/// Lets the city page close an open building radial menu before asking to exit.
class CitySceneController {
  bool Function()? _closeMenu;

  /// Closes the radial menu if open; returns true if it was closed.
  bool closeMenu() => _closeMenu?.call() ?? false;
}

/// Isometric City View using `assets/city_iso/city_world.webp` (1448×1873).
class CityIsoScene extends StatefulWidget {
  const CityIsoScene({
    super.key,
    required this.state,
    required this.onTapSlot,
    this.onRadialAction,
    this.initialSelectedSlot,
    this.initialCameraCenter,
    this.sideMenuOpen = true,
    this.topInset,
    this.controller,
  });

  final CityState state;
  final bool sideMenuOpen;
  final CitySceneController? controller;

  /// Height of the bars over the city, the new-player guide included, without the
  /// phone's own status bar. Null uses the usual height.
  final double? topInset;
  final void Function(CitySlot slot) onTapSlot;

  /// When provided, tapping a building shows radial buttons around it instead of
  /// covering the city with a sheet. Actions only include server-supported verbs.
  final void Function(CitySlot slot, String action)? onRadialAction;

  /// Optional pre-selected slot (used by preview rendering for Screen 6).
  final CitySlot? initialSelectedSlot;

  /// Optional world coordinate to center the camera on at first layout (for previews).
  final Offset? initialCameraCenter;

  /// Returns only the server-supported radial actions for [slot] in [city].
  /// Unsupported actions (like palace skin picker) are never included.
  static List<String> radialActionKeys(City city, CitySlot slot) {
    final building = slot.isPlot
        ? city.buildingOnPlot(slot.plot!)
        : city.buildingOfType(slot.type!);
    if (building == null) {
      return const ['build'];
    }
    final actions = <String>['details'];
    final active = city.actionFor(building.id);
    if (active != null) {
      actions.add('speedup');
    } else if (building.next != null) {
      actions.add('upgrade');
    }
    if (building.level >= 1) {
      switch (building.type) {
        case 'barracks':
        case 'infantry_camp':
        case 'archery_camp':
        case 'cavalry_camp':
        case 'siege_workshop':
          actions.add('train');
        case 'hospital':
          actions.add('heal');
        case 'house_of_wisdom':
          actions.add('research');
        case 'hero_hall':
          actions.add('heroes');
        case 'forge':
          actions.add('forge');
        case 'mews':
          actions.add('pets');
        case 'embassy':
          actions.add('reinforce');
      }
    }
    return actions;
  }

  /// Returns the radial action key that should receive [GuideSpotlight] for [slot],
  /// or null if the active tutorial step does not target [slot].
  static String? guidedRadialAction(
    City city,
    CitySlot slot,
    List<String> actionKeys,
  ) {
    final step = GuideStep.of(city);
    if (step == null || step.ready) return null;
    final matchesSlot = step.building == slot.type ||
        (step.hint == 'army' &&
            (slot.type == 'infantry_camp' || slot.type == 'barracks'));
    if (!matchesSlot) return null;
    if (actionKeys.contains('build')) return 'build';
    if (step.hint == 'research' && actionKeys.contains('research')) {
      return 'research';
    }
    if (step.hint == 'army' && actionKeys.contains('train')) return 'train';
    if (step.hint == 'heroes' && actionKeys.contains('heroes')) {
      return 'heroes';
    }
    if (actionKeys.contains('speedup')) return 'speedup';
    if (actionKeys.contains('upgrade')) return 'upgrade';
    if (actionKeys.contains('details')) return 'details';
    return null;
  }

  /// Widest zoom: always fills the entire viewport with ZERO empty space outside ground.
  static double minScaleFor(Size viewport) => math
      .max(
        viewport.width / CityIsoLayout.world.width,
        viewport.height / CityIsoLayout.world.height,
      )
      .clamp(0.1, 2.0)
      .toDouble();

  static const double maxScale = 1.8;

  /// Opening zoom: closer on the Palace and surrounding plaza (~4–6 buildings visible),
  /// but never so close that the palace and its name need more than [room] pixels.
  static double startScaleFor(Size viewport, {double? room}) {
    final widest = minScaleFor(viewport);
    var scale = math.max(widest * 1.85, viewport.width / 760.0);
    if (room != null) {
      scale = math.min(scale, (room - _nameHeight) / _roofToName);
    }
    return scale.clamp(widest, maxScale).toDouble();
  }

  /// From the roof of the palace down to its name, in world pixels.
  static const _roofToName = 223.0;

  /// The name of the palace with a little air under it. It doesn't grow with the zoom.
  static const _nameHeight = 30.0;

  /// Room the whole palace and its name take on the screen at [scale].
  static double _palaceRoom(double scale) => _roofToName * scale + _nameHeight;

  /// The row of small buttons (rankings, mail, settings) under the bars.
  static const _smallButtons = 42.0;

  /// The lowest the top of the painted world may stand on the screen: at any zoom the
  /// palace can come down clear of everything above it, and no lower.
  static double lowestWorldTop(double safeTop) => safeTop + _smallButtons;

  /// World pixels of sky painted above the picture: enough at the widest zoom.
  static double skyHeight(Size viewport, double safeTop) =>
      lowestWorldTop(safeTop) / minScaleFor(viewport);

  /// The place in the city the new-player guide points at, if any.
  static CitySlot? guidedSlot(City city) {
    final type = GuideStep.of(city)?.building;
    if (type == null) return null;
    return CityIsoLayout.slots.where((s) => s.type == type).firstOrNull;
  }

  /// Center of the guide's arrow, or null while its place is out of sight: an arrow
  /// pushed to the edge would point at whatever button stands there.
  static Offset? guideArrowAt(
    Matrix4 view,
    CitySlot slot,
    Size viewport,
    double safeTop,
    double safeBottom, {
    required bool building,
    bool timer = false,
  }) {
    final base = MatrixUtils.transformPoint(view, slot.center);
    final scale = view.entry(0, 0);
    final double up;
    if (slot.type == 'palace') {
      up = math.max(106 * scale, 46); // on its walls, above the timer
    } else if (building) {
      up = 42 * scale + (timer ? 58 : 26); // above the name and the timer
    } else {
      up = 34;
    }
    final at = base - Offset(0, up);
    final inSight = at.dx >= 26 &&
        at.dx <= viewport.width - 26 &&
        at.dy >= lowestWorldTop(safeTop) + 14 &&
        at.dy <= safeBottom - 24;
    return inSight ? at : null;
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
      final constructingNew =
          building.level == 0 && city.actionFor(building.id) != null;
      final path = CityIsoLayout.spriteAsset(
        building.type,
        level: building.level,
        constructingNew: constructingNew,
      );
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
  double _safeTop = 0;
  double _safeBottom = 0;
  String? _guided;
  bool _appVisible = true;
  CitySlot? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialSelectedSlot;
    widget.controller?._closeMenu = _closeRadialMenu;
    WidgetsBinding.instance.addObserver(this);
    GameAudio.instance.addListener(_syncAmbientTicker);
    _controller.addListener(_limitSky);
  }

  bool _closeRadialMenu() {
    if (_selected == null || widget.onRadialAction == null) return false;
    setState(() => _selected = null);
    return true;
  }

  @override
  void didUpdateWidget(covariant CityIsoScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller?._closeMenu == _closeRadialMenu) {
        oldWidget.controller?._closeMenu = null;
      }
      widget.controller?._closeMenu = _closeRadialMenu;
    }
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
    if (widget.controller?._closeMenu == _closeRadialMenu) {
      widget.controller?._closeMenu = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    GameAudio.instance.removeListener(_syncAmbientTicker);
    _ambient.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Keeps the sky over the city from being pulled lower than the bars need.
  void _limitSky() {
    final matrix = _controller.value;
    final lowest = CityIsoScene.lowestWorldTop(_safeTop);
    if (matrix.entry(1, 3) <= lowest + 0.01) return;
    _controller.value = matrix.clone()..setEntry(1, 3, lowest);
  }

  /// Puts the world point [focus] at [at] on the screen, inside the city's edges.
  Matrix4 _viewAt(Size viewport, double scale, Offset focus, Offset at) {
    final minTx = viewport.width - CityIsoLayout.world.width * scale;
    final minTy = viewport.height - CityIsoLayout.world.height * scale;
    final tx = (at.dx - focus.dx * scale).clamp(math.min(0.0, minTx), 0.0);
    final ty = (at.dy - focus.dy * scale)
        .clamp(minTy, math.max(minTy, CityIsoScene.lowestWorldTop(_safeTop)));
    return Matrix4.diagonal3Values(scale, scale, scale)
      ..setEntry(0, 3, tx.toDouble())
      ..setEntry(1, 3, ty.toDouble());
  }

  /// The whole palace, its name and its timer, right under the bars.
  Matrix4 _startView(Size viewport) => _viewAt(
        viewport,
        CityIsoScene.startScaleFor(viewport,
            room: _safeBottom - CityIsoScene.lowestWorldTop(_safeTop)),
        Offset(CityIsoLayout.world.width / 2, CityIsoLayout.palaceTop),
        Offset(viewport.width / 2, CityIsoScene.lowestWorldTop(_safeTop)),
      );

  /// The bars grew or shrank (the guide appeared, opened or closed): a palace that was
  /// in full view stays in full view, its name included, zooming out when it must.
  Matrix4 _followBars(Matrix4 view, Size viewport, double oldSafeTop) {
    double startScale(double safeTop) => CityIsoScene.startScaleFor(viewport,
        room: _safeBottom - CityIsoScene.lowestWorldTop(safeTop));

    final scale = view.entry(0, 0);
    final top = view.entry(1, 3) + CityIsoLayout.palaceTop * scale;
    if (top < CityIsoScene.lowestWorldTop(oldSafeTop) - 1) return view;

    final untouched = (scale - startScale(oldSafeTop)).abs() < 0.001;
    final nameInSight =
        top + CityIsoScene._palaceRoom(scale) <= _safeBottom + 1;
    final newScale = untouched
        ? startScale(_safeTop)
        : nameInSight
            ? math.min(scale, startScale(_safeTop))
            : scale;
    var newTop = top + _safeTop - oldSafeTop;
    if (untouched || nameInSight) {
      final lowest = CityIsoScene.lowestWorldTop(_safeTop);
      newTop = newTop.clamp(lowest,
          math.max(lowest, _safeBottom - CityIsoScene._palaceRoom(newScale)));
    }
    final middle = viewport.width / 2;
    return _viewAt(
      viewport,
      newScale,
      Offset((middle - view.entry(0, 3)) / scale, CityIsoLayout.palaceTop),
      Offset(middle, newTop),
    );
  }

  /// Moves the city, without zooming, when the place the guide asks for is out of sight.
  Matrix4 _showGuided(Matrix4 view, Size viewport, City city) {
    final slot = CityIsoScene.guidedSlot(city);
    if (slot == null ||
        CityIsoScene.guideArrowAt(view, slot, viewport, _safeTop, _safeBottom,
                building: city.buildingOfType(slot.type!) != null) !=
            null) {
      return view;
    }
    final middle = (CityIsoScene.lowestWorldTop(_safeTop) + _safeBottom) / 2;
    return _viewAt(viewport, view.entry(0, 0), slot.center,
        Offset(viewport.width / 2, middle + 30));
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

  /// The lowest line the building buttons may reach: over the running timers, which
  /// stand one above the other on top of the builders.
  double get _buttonsBottom {
    final city = widget.state.city!;
    final timers = [
      city.forge.actions,
      city.research.actions,
      city.army.trainActions,
      city.army.healActions,
    ].where((actions) => actions.isNotEmpty).length;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return _safeBottom - timers * 37 * math.max(1, scale);
  }

  /// Centers [slot] in the visible city area when it is near any viewport edge.
  Matrix4 _centerIfNearEdge(Matrix4 view, Size viewport, CitySlot slot) {
    final screenPt = MatrixUtils.transformPoint(view, slot.center);
    final top = CityIsoScene.lowestWorldTop(_safeTop);
    final nearEdge = screenPt.dx < 110.0 ||
        screenPt.dx > viewport.width - 110.0 ||
        screenPt.dy < top + 90.0 ||
        screenPt.dy > _buttonsBottom - 105.0;
    if (!nearEdge) return view;
    final middleY = (top + _buttonsBottom) / 2;
    return _viewAt(
      viewport,
      view.entry(0, 0),
      slot.center,
      Offset(viewport.width / 2, middleY),
    );
  }

  void _tapSlot(CitySlot slot) {
    HapticFeedback.selectionClick();
    GameAudio.instance.playSfx(GameSfx.buttonClick);
    setState(() => _selected = slot);
    if (widget.onRadialAction != null && _viewport != null) {
      _controller.value =
          _centerIfNearEdge(_controller.value, _viewport!, slot);
    } else if (widget.onRadialAction == null) {
      widget.onTapSlot(slot);
    }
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
        final safeTop =
            padding.top + (widget.topInset ?? (guideActive ? 172.0 : 118.0));
        final safeBottom = viewport.height - padding.bottom - 148.0;
        final guided = CityIsoScene.guidedSlot(city)?.type;

        final resized = _viewport != viewport;
        if (resized || _safeTop != safeTop || _guided != guided) {
          final oldSafeTop = _safeTop;
          _viewport = viewport;
          _safeTop = safeTop;
          _safeBottom = safeBottom;
          var target = resized
              ? _startView(viewport)
              : _followBars(_controller.value, viewport, oldSafeTop);
          if (resized || _guided != guided) {
            target = _showGuided(target, viewport, city);
          }
          if (resized &&
              widget.initialSelectedSlot != null &&
              widget.onRadialAction != null) {
            target = _centerIfNearEdge(
                target, viewport, widget.initialSelectedSlot!);
          } else if (resized && widget.initialCameraCenter != null) {
            final top = CityIsoScene.lowestWorldTop(_safeTop);
            final middleY = (top + _safeBottom) / 2;
            target = _viewAt(
              viewport,
              target.entry(0, 0),
              widget.initialCameraCenter!,
              Offset(viewport.width / 2, middleY),
            );
          }
          _guided = guided;
          if (resized) _controller.value = target;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _controller.value = target;
          });
        }
        final sky = CityIsoScene.skyHeight(viewport, safeTop);

        final worldCacheW =
            (viewport.width * dpr * 1.4).round().clamp(720, 1448);

        final scene = Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Color(0xFF3E4E2B))),
            Positioned.fill(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: InteractiveViewer(
                  transformationController: _controller,
                  constrained: false,
                  boundaryMargin: EdgeInsets.only(top: sky),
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
                          Positioned(
                            left: 0,
                            right: 0,
                            top: 1 - _SkyReflection.height,
                            height: _SkyReflection.height,
                            child: IgnorePointer(
                              child: _SkyReflection(cacheWidth: worldCacheW),
                            ),
                          ),
                          // Two pixels under the picture, so no line shows between them.
                          Positioned(
                            left: 0,
                            right: 0,
                            top: -sky,
                            height: sky + 2,
                            child: const IgnorePointer(
                              child: CustomPaint(
                                key: Key('iso_sky'),
                                painter: _IsoSkyPainter(),
                              ),
                            ),
                          ),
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
                                builder: (_, __) => Stack(
                                  children: [
                                    Positioned.fill(
                                      child: CustomPaint(
                                        key: const Key('iso_ambient_painter'),
                                        painter: IsoAmbientPainter(
                                          t: _ambient.value,
                                          reducedMotion:
                                              GameAudio.instance.reducedMotion,
                                          hasForge: (city
                                                      .buildingOfType('forge')
                                                      ?.level ??
                                                  0) >=
                                              1,
                                        ),
                                      ),
                                    ),
                                    IsoPeopleLayer(
                                      t: _ambient.value,
                                      reducedMotion:
                                          GameAudio.instance.reducedMotion,
                                    ),
                                  ],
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
                onRadialAction: widget.onRadialAction == null
                    ? null
                    : (slot, action) {
                        setState(() => _selected = null);
                        widget.onRadialAction!(slot, action);
                      },
              ),
            ),
          ],
        );

        if (widget.controller != null) return scene;
        // Standalone fallback when mounted without CityPage's PopScope.
        return PopScope(
          canPop: _selected == null || widget.onRadialAction == null,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) setState(() => _selected = null);
          },
          child: scene,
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

    final constructingNew =
        building.level == 0 && city.actionFor(building.id) != null;
    final assetPath = CityIsoLayout.spriteAsset(
      building.type,
      level: building.level,
      constructingNew: constructingNew,
    );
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

    if (building.level == 0 && !constructingNew) {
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
    this.onRadialAction,
  });

  final TransformationController controller;
  final Size viewport;
  final double safeTop;
  final double safeBottom;
  final double sideMenuHeight;
  final CityState state;
  final CitySlot? selected;
  final void Function(CitySlot slot) onTapSlot;
  final void Function(CitySlot slot, String action)? onRadialAction;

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
              fromMenuSide < (pos.dy <= safeTop + 34 ? 204 : 78);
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

          if (action != null && visible && !(selected != null && onRadialAction != null)) {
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
              (ready.contains(building.type) ||
                  (slot.type != null && ready.contains(slot.type))) &&
              visible &&
              !(selected != null && onRadialAction != null)) {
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
          } else if (building != null &&
              building.level >= 1 &&
              ((City.isCampBuilding(building.type) &&
                      city.army.activeActionFor(
                            City.troopTypeForCamp(building.type) ?? 'infantry',
                          ) ==
                          null) ||
                  (building.type == 'house_of_wisdom' &&
                      city.research.actions.isEmpty)) &&
              visible &&
              !(selected != null && onRadialAction != null)) {
            final zPos = pos - const Offset(0, 22);
            timers.add(Rect.fromCenter(center: zPos, width: 52, height: 18));
            final openAction =
                City.isCampBuilding(building.type) ? 'train' : 'research';
            extras.add(
              Positioned(
                left: zPos.dx - 26,
                top: zPos.dy - 9,
                width: 52,
                child: GestureDetector(
                  key: ValueKey('sleep_badge_${building.type}'),
                  onTap: () => onRadialAction != null
                      ? onRadialAction!(slot, openAction)
                      : onTapSlot(slot),
                  child: Container(
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xE8132238),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: const Color(0xAA78B6F0),
                        width: 1,
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bedtime_rounded,
                          size: 10,
                          color: Color(0xFF9CC9FF),
                        ),
                        SizedBox(width: 2),
                        Text(
                          'Zzz',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: Color(0xFFD6EAFF),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
        }

        final radialOpen = selected != null && onRadialAction != null;

        // Guide arrow pointing to current tutorial target building (hidden while radial
        // menu is open on that building because GuideSpotlight moves to its radial button).
        final guidedSlot = CityIsoScene.guidedSlot(city);
        final guidedBuilding =
            guidedSlot == null ? null : city.buildingOfType(guidedSlot.type!);
        final at = guidedSlot == null || (radialOpen && selected == guidedSlot)
            ? null
            : CityIsoScene.guideArrowAt(
                matrix,
                guidedSlot,
                viewport,
                safeTop,
                safeBottom,
                building: guidedBuilding != null,
                timer: guidedBuilding != null &&
                    city.actionFor(guidedBuilding.id) != null,
              );
        if (guidedSlot != null && at != null) {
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

        // Radial buttons around the selected building (Screen 6) — city stays visible.
        if (radialOpen) {
          final sel = selected!;
          final screenPt = MatrixUtils.transformPoint(matrix, sel.center);
          final selBuilding = sel.isPlot
              ? city.buildingOnPlot(sel.plot!)
              : city.buildingOfType(sel.type!);
          final actionKeys = CityIsoScene.radialActionKeys(city, sel);
          final guidedAction =
              CityIsoScene.guidedRadialAction(city, sel, actionKeys);
          extras.add(
            _IsoRadialMenu(
              key: const Key('iso_radial_menu'),
              slot: sel,
              building: selBuilding,
              anchor: screenPt,
              viewport: viewport,
              safeTop: CityIsoScene.lowestWorldTop(safeTop),
              safeBottom: safeBottom,
              actionKeys: actionKeys,
              guidedAction: guidedAction,
              onAction: (action) => onRadialAction!(sel, action),
            ),
          );
        }

        // Hide all other building names while the radial menu is open.
        final labels = radialOpen
            ? const <Widget>[]
            : () {
                final places = layoutLabels(requests, obstacles: timers);
                return <Widget>[
                  for (final (i, build) in builders.indexed)
                    if (build(places[i]) case final w?) w,
                ];
              }();

        return Directionality(
          textDirection: TextDirection.ltr,
          child:
              Stack(clipBehavior: Clip.none, children: [...labels, ...extras]),
        );
      },
    );
  }
}

/// The first rows of the picture, upside down and fading out upwards, so the clouds cut
/// by its edge end softly in the painted sky instead of in a straight line.
class _SkyReflection extends StatelessWidget {
  const _SkyReflection({required this.cacheWidth});

  final int cacheWidth;

  static const height = 72.0;

  /// Rows of the picture used: under them the mountains start.
  static const _rows = 30.0;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: Transform.flip(
          flipY: true,
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: 0,
            maxHeight: double.infinity,
            child: SizedBox(
              width: CityIsoLayout.world.width,
              height: CityIsoLayout.world.height * height / _rows,
              child: Image.asset(
                CityIsoLayout.worldAsset,
                fit: BoxFit.fill,
                cacheWidth: cacheWidth,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      );
}

/// Evening sky over `city_world.webp`: starts with the colors of the picture's own top
/// edge, from gold to grey, and darkens upwards.
class _IsoSkyPainter extends CustomPainter {
  const _IsoSkyPainter();

  /// Average colors of the picture's first rows, left to right.
  static const _edge = [
    Color(0xFFFEED9D),
    Color(0xFFFEE09C),
    Color(0xFFFDDD9B),
    Color(0xFFF7C89A),
    Color(0xFFF0CAA4),
    Color(0xFFEDCBA6),
    Color(0xFFE6C7A8),
    Color(0xFFD5BFB0),
    Color(0xFFC9BCB7),
    Color(0xFFC2B9B9),
    Color(0xFFBCB7BB),
    Color(0xFFB6B4BA),
    Color(0xFFB2B1B7),
    Color(0xFFB1B0B8),
    Color(0xFFAFAFB5),
    Color(0xFFABABB3),
    Color(0xFFA8A6B0),
  ];

  /// World pixels from the picture up to the darkest sky.
  static const _fade = 620.0;

  /// How the sky darkens upwards: share of [_fade], and the night color laid over.
  static const _night = [
    (0.0, Color(0x001F2B45)),
    (.3, Color(0x3D2B3654)),
    (.65, Color(0x9E243050)),
    (1.0, Color(0xF01A2540)),
  ];

  static Color _nightAt(double up) {
    final at = (up / _fade).clamp(0.0, 1.0);
    final next = _night.indexWhere((n) => n.$1 >= at);
    if (next <= 0) return _night.first.$2;
    final (from, a) = _night[next - 1];
    final (to, b) = _night[next];
    return Color.lerp(a, b, (at - from) / (to - from))!;
  }

  /// One pass of colored corners: gradients over each other, or a fade in an offscreen
  /// layer, make every frame of the city slower.
  @override
  void paint(Canvas canvas, Size size) {
    const reflection = _SkyReflection.height;
    // Height over the picture, and how solid the sky is there: it clears over the
    // reflection of the clouds.
    final rows = [
      (size.height, 1.0),
      (_fade, 1.0),
      (_fade * .65, 1.0),
      (_fade * .3, 1.0),
      (reflection, 1.0),
      (reflection * .7, .78),
      (reflection * .35, .31),
      (0.0, 0.0),
    ];
    final columns = _edge.length;
    final sky = ui.Vertices(
      ui.VertexMode.triangles,
      [
        for (final (up, _) in rows)
          for (var i = 0; i < columns; i++)
            Offset(size.width * i / (columns - 1), size.height - up),
      ],
      colors: [
        for (final (up, solid) in rows)
          for (final color in _edge)
            Color.alphaBlend(_nightAt(up), color).withValues(alpha: solid),
      ],
      indices: [
        for (var row = 0; row < rows.length - 1; row++)
          for (var i = 0; i < columns - 1; i++) ...[
            row * columns + i,
            row * columns + i + 1,
            (row + 1) * columns + i,
            row * columns + i + 1,
            (row + 1) * columns + i + 1,
            (row + 1) * columns + i,
          ],
      ],
    );
    canvas.drawVertices(sky, BlendMode.dst, Paint());
    sky.dispose();
  }

  @override
  bool shouldRepaint(_IsoSkyPainter old) => false;
}

/// Lightweight ambient effects on `city_world.webp` (1448×1873):
/// forge chimney smoke (only when forge level >= 1) and waterfall/fountain/river glints.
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
    // Courtyard fountain
    Offset(724, 712),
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
  }

  @override
  bool shouldRepaint(IsoAmbientPainter old) =>
      old.t != t ||
      old.reducedMotion != reducedMotion ||
      old.hasForge != hasForge;
}

/// Walking citizens using `assets/people/walk_<role>_<front|back>.webp` (768x192,
/// 4 frames of 192x192 played at 6 FPS over the 28-second ambient loop).
/// Purely decorative (`IgnorePointer`), pauses under `reducedMotion` and off-screen.
class IsoPeopleLayer extends StatelessWidget {
  const IsoPeopleLayer({
    super.key,
    required this.t,
    this.reducedMotion = false,
  });

  final double t;
  final bool reducedMotion;

  static const int frameCount = 4;
  static const double fps = 6.0;
  static const double loopSeconds = 28.0;
  static const double spriteSize = 34.0;

  /// Integer cycle counts per 28-second loop so walkers never jump on loop wrap.
  static const walkers = <({
    String role,
    Offset start,
    Offset end,
    int cycles,
    double phase,
  })>[
    (
      role: 'guard',
      start: Offset(570, 670),
      end: Offset(630, 830),
      cycles: 1,
      phase: 0.0,
    ),
    (
      role: 'man',
      start: Offset(880, 670),
      end: Offset(820, 830),
      cycles: 1,
      phase: 0.35,
    ),
    (
      role: 'porter',
      start: Offset(706, 1020),
      end: Offset(740, 1380),
      cycles: 1,
      phase: 0.55,
    ),
    (
      role: 'woman',
      start: Offset(660, 815),
      end: Offset(790, 815),
      cycles: 1,
      phase: 0.15,
    ),
  ];

  /// Active spritesheet frame (`0..3`) at normalized loop progress [t] (`0..1`).
  static int frameAt(double t, {int offset = 0}) =>
      (((t * loopSeconds * fps).floor()) + offset) % frameCount;

  /// Computes walker position, facing, and horizontal flip at loop progress [t].
  static ({Offset pos, bool back, bool flipX}) poseAt(
    ({String role, Offset start, Offset end, int cycles, double phase}) w,
    double t,
  ) {
    final cycle = (t * w.cycles + w.phase) % 1.0;
    final forward = cycle < 0.5;
    final u = forward ? (cycle * 2.0) : (2.0 - cycle * 2.0);
    final pos = Offset.lerp(w.start, w.end, u)!;
    final dir = forward ? 1.0 : -1.0;
    final dx = (w.end.dx - w.start.dx) * dir;
    final dy = (w.end.dy - w.start.dy) * dir;
    final back = dy < -8.0;
    final flipX = dx > 0.5;
    return (pos: pos, back: back, flipX: flipX);
  }

  @override
  Widget build(BuildContext context) {
    if (reducedMotion) return const SizedBox.shrink();

    return IgnorePointer(
      key: const Key('iso_people_layer'),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (i, w) in walkers.indexed) _buildWalker(w, i),
        ],
      ),
    );
  }

  Widget _buildWalker(
    ({String role, Offset start, Offset end, int cycles, double phase}) w,
    int index,
  ) {
    final pose = poseAt(w, t);
    final frame = frameAt(t, offset: index);
    final path = GameArt.peopleWalk(w.role, back: pose.back);

    Widget sprite = ClipRect(
      child: SizedBox(
        width: spriteSize,
        height: spriteSize,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: -frame * spriteSize,
              top: 0,
              width: spriteSize * frameCount,
              height: spriteSize,
              child: Image.asset(
                path,
                width: spriteSize * frameCount,
                height: spriteSize,
                fit: BoxFit.fill,
                cacheWidth: 256,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    );

    if (pose.flipX) {
      sprite = Transform.flip(flipX: true, child: sprite);
    }

    return Positioned(
      left: pose.pos.dx - spriteSize / 2,
      top: pose.pos.dy - spriteSize * 0.85,
      width: spriteSize,
      height: spriteSize,
      child: sprite,
    );
  }
}

/// Circular `Kit2RoundButton` ring around the tapped building (Screen 6).
class _IsoRadialMenu extends StatelessWidget {
  const _IsoRadialMenu({
    super.key,
    required this.slot,
    required this.building,
    required this.anchor,
    required this.viewport,
    required this.safeTop,
    required this.safeBottom,
    required this.actionKeys,
    required this.onAction,
    this.guidedAction,
  });

  final CitySlot slot;
  final BuildingInfo? building;
  final Offset anchor;
  final Size viewport;
  final double safeTop;
  final double safeBottom;
  final List<String> actionKeys;
  final ValueChanged<String> onAction;
  final String? guidedAction;

  String _label(AppStrings s, String key) => switch (key) {
        'details' => s.detailsShort,
        'upgrade' => s.upgrade,
        'build' => s.build,
        'speedup' => s.speedupShort,
        'train' => s.radialTrain,
        'heal' => s.radialHeal,
        'research' => s.researchTree,
        'heroes' => s.menu('heroes'),
        'forge' => s.radialForge,
        'pets' => s.radialHunt,
        'reinforce' => s.radialReinforce,
        _ => key,
      };

  static String? radialIconAsset(String key) => switch (key) {
        'details' => null,
        'upgrade' => GameArt.war('promote'),
        'build' => GameArt.menu('builder'),
        'speedup' => GameArt.menu('speedup'),
        'train' => GameArt.itemPicture('speedup_training'),
        'heal' => GameArt.itemPicture('speedup_healing'),
        'research' => GameArt.itemPicture('speedup_research'),
        'heroes' => GameArt.menu('heroes'),
        'forge' => GameArt.achievement('forge_master'),
        'pets' => GameArt.emblem('falcon'),
        'reinforce' => GameArt.war('defense'),
        _ => GameArt.menu('city'),
      };

  Widget _iconWidget(String key) {
    if (key == 'details') {
      return Container(
        key: const Key('radial_details_i'),
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Kit2Colors.title, width: 1.8),
        ),
        child: const Text(
          'i',
          style: TextStyle(
            color: Kit2Colors.title,
            fontSize: 15,
            height: 1.0,
            fontWeight: FontWeight.w900,
          ),
        ),
      );
    }
    final asset = radialIconAsset(key);
    if (asset == null) {
      return const Icon(Icons.touch_app, size: 20, color: Kit2Colors.title);
    }
    return Padding(
      padding: const EdgeInsets.all(8),
      child: GameAssetImage(
        assetPath: asset,
        width: 28,
        height: 28,
        decodeWidth: 48,
        fallback: const Icon(
          Icons.touch_app,
          size: 20,
          color: Kit2Colors.title,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final title = building != null
        ? (building!.level > 0
            ? '${s.building(building!.type)} · ${building!.level}'
            : s.building(building!.type))
        : (slot.isPlot ? s.emptyPlot : s.building(slot.type!));

    final cx = anchor.dx
        .clamp(100.0, math.max(100.0, viewport.width - 100.0))
        .toDouble();
    final cy = anchor.dy
        .clamp(safeTop + 56.0, math.max(safeTop + 56.0, safeBottom - 84.0))
        .toDouble();
    final n = actionKeys.length;
    final radius = n <= 2 ? 68.0 : 88.0;
    const btnSize = 48.0;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Building name pill above the building (clears side menu and keeps building visible).
        Positioned(
          left: (cx - 86.0)
              .clamp(70.0, math.max(70.0, viewport.width - 180.0))
              .toDouble(),
          top: (cy - 64.0)
              .clamp(safeTop, math.max(safeTop, safeBottom - 110.0))
              .toDouble(),
          width: 172,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xEB0A1220),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Kit2Colors.line, width: 1.2),
                boxShadow: const [
                  BoxShadow(color: Color(0xAA000000), blurRadius: 8),
                ],
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  maxLines: 1,
                  style: const TextStyle(
                    color: Kit2Colors.title,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
        ),
        // Arc of circular buttons below the building so the building stays visible.
        for (var i = 0; i < n; i++)
          () {
            final key = actionKeys[i];
            const btnW = btnSize + 16.0;
            final angle = n == 1
                ? math.pi / 2
                : math.pi * 0.12 + (math.pi * 0.76) * (i / (n - 1));
            final bx = (cx + math.cos(angle) * radius - btnW / 2)
                .clamp(6.0, math.max(6.0, viewport.width - btnW - 6.0))
                .toDouble();
            final by = (cy + math.sin(angle) * radius * 0.72 - btnSize / 2)
                .clamp(safeTop, math.max(safeTop, safeBottom - btnSize - 22.0))
                .toDouble();

            return Positioned(
              key: Key('radial_action_$key'),
              left: bx,
              top: by,
              width: btnW,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GuideSpotlight(
                    active: guidedAction == key,
                    circular: true,
                    arrowOnTop: true,
                    child: Kit2RoundButton(
                      size: btnSize,
                      label: _label(s, key),
                      onTap: () => onAction(key),
                      child: _iconWidget(key),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xE60A1220),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                          color: const Color(0x88D9A441), width: 0.7),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _label(s, key),
                        maxLines: 1,
                        style: const TextStyle(
                          color: Kit2Colors.title,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }(),
      ],
    );
  }
}
