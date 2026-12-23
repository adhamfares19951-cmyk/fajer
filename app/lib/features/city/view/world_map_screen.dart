import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/city_destination.dart';
import 'battle_screen.dart';
import 'block_player.dart';
import 'count_badge.dart';
import 'mail_screen.dart';
import 'requirement_line.dart';

Future<void> showWorldMapScreen(
  BuildContext context, {
  int? initialX,
  int? initialY,
}) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: WorldMapScreen(initialX: initialX, initialY: initialY),
      ),
    ),
  );
}

/// Pure viewport geometry helpers for the 500×500 sparse world map.
class WorldMapViewport {
  const WorldMapViewport._();

  static const double cellSize = 64.0;
  static const double minScale = 0.55;
  static const double maxScale = 2.0;

  /// Tile rectangle `[minX..maxX] × [minY..maxY]` visible in [viewport] around `(cameraX, cameraY)`.
  static ({int minX, int maxX, int minY, int maxY}) visibleBounds({
    required Size viewport,
    required double cameraX,
    required double cameraY,
    required double scale,
    required int mapSize,
    int padTiles = 1,
  }) {
    final step = cellSize * scale;
    final halfW = (viewport.width / 2) / step;
    final halfH = (viewport.height / 2) / step;
    final maxCoord = math.max(0, mapSize - 1);
    return (
      minX: (cameraX - halfW).floor().clamp(0, maxCoord) - padTiles < 0
          ? 0
          : ((cameraX - halfW).floor() - padTiles).clamp(0, maxCoord),
      maxX: ((cameraX + halfW).ceil() + padTiles).clamp(0, maxCoord),
      minY: ((cameraY - halfH).floor() - padTiles).clamp(0, maxCoord),
      maxY: ((cameraY + halfH).ceil() + padTiles).clamp(0, maxCoord),
    );
  }

  /// Canonical chunk centers covering `[minX..maxX] × [minY..maxY]` without overlap waste.
  static List<(int, int)> chunkCentersFor({
    required int minX,
    required int maxX,
    required int minY,
    required int maxY,
    required int radius,
    required int mapSize,
  }) {
    final stride = radius * 2 + 1;
    final minCenter = radius;
    final maxCenter = math.max(radius, mapSize - 1 - radius);

    int clampCenter(int c) => c.clamp(minCenter, maxCenter);

    final startGx = minX ~/ stride;
    final endGx = maxX ~/ stride;
    final startGy = minY ~/ stride;
    final endGy = maxY ~/ stride;

    final out = <(int, int)>[];
    final seen = <(int, int)>{};
    for (var gy = startGy; gy <= endGy; gy++) {
      for (var gx = startGx; gx <= endGx; gx++) {
        final cx = clampCenter(gx * stride + radius);
        final cy = clampCenter(gy * stride + radius);
        if (seen.add((cx, cy))) {
          out.add((cx, cy));
        }
      }
    }
    return out;
  }

  /// Andalusian region fallback matching `MapService::regionAt`.
  static String regionAt(int x, int y, int size) {
    final centre = size ~/ 2;
    final dx = x - centre;
    final dy = y - centre;
    if (dx * dx + dy * dy <= 65 * 65) return 'cordoba';
    if (y < size ~/ 3) return 'mountains';
    if (y > (size * 2) ~/ 3) return 'coasts';
    return 'plains';
  }
}

class _LoadedChunkRect {
  const _LoadedChunkRect({
    required this.cx,
    required this.cy,
    required this.radius,
    required this.region,
  });

  final int cx;
  final int cy;
  final int radius;
  final String region;

  bool contains(int x, int y) =>
      x >= cx - radius &&
      x <= cx + radius &&
      y >= cy - radius &&
      y <= cy + radius;
}

class WorldMapScreen extends StatefulWidget {
  const WorldMapScreen({super.key, this.initialX, this.initialY});

  final int? initialX;
  final int? initialY;

  @override
  State<WorldMapScreen> createState() => _WorldMapScreenState();
}

class _WorldMapScreenState extends State<WorldMapScreen> {
  static const _maxCachedChunks = 48;

  final Map<String, Map<String, dynamic>> _tilesByCoord = {};
  final Map<String, _LoadedChunkRect> _loadedChunks = {};
  final Set<String> _inFlightChunks = {};

  bool _initialLoading = true;
  bool _fetching = false;
  int _mapSize = 500;
  int _radius = 6;
  String _region = 'plains';

  double _cameraX = 250.0;
  double _cameraY = 250.0;
  double _scale = 1.0;

  // Pinch-zoom & drag tracking
  double _scaleStart = 1.0;
  Offset _lastFocal = Offset.zero;
  Size _viewport = Size.zero;
  Timer? _loadDebounce;

  @override
  void initState() {
    super.initState();
    final city = context.read<CityCubit>().state.city;
    final startX = widget.initialX ?? city?.x ?? 250;
    final startY = widget.initialY ?? city?.y ?? 250;
    _cameraX = startX.toDouble();
    _cameraY = startY.toDouble();
    _fetchChunkAt(startX, startY, force: true, isInitial: true);
  }

  @override
  void dispose() {
    _loadDebounce?.cancel();
    super.dispose();
  }

  String _chunkKey(int cx, int cy) => '$cx,$cy';

  bool _isPointCovered(int x, int y) =>
      _loadedChunks.values.any((r) => r.contains(x, y));

  String _regionForCamera() {
    final x = _cameraX.round().clamp(0, _mapSize - 1);
    final y = _cameraY.round().clamp(0, _mapSize - 1);
    for (final rect in _loadedChunks.values) {
      if (rect.contains(x, y)) return rect.region;
    }
    return _loadedChunks.isEmpty
        ? _region
        : WorldMapViewport.regionAt(x, y, _mapSize);
  }

  Future<void> _fetchChunkAt(
    int x,
    int y, {
    bool force = false,
    bool isInitial = false,
  }) async {
    final clampedX = x.clamp(0, _mapSize - 1);
    final clampedY = y.clamp(0, _mapSize - 1);
    final key = _chunkKey(clampedX, clampedY);

    if (!force && (_loadedChunks.containsKey(key) || _inFlightChunks.contains(key))) {
      return;
    }
    _inFlightChunks.add(key);
    if (mounted) {
      setState(() {
        if (isInitial) _initialLoading = true;
        _fetching = true;
      });
    }

    try {
      final chunk =
          await context.read<CityCubit>().fetchMapChunk(x: clampedX, y: clampedY);
      if (!mounted) return;
      final cx = (chunk['center_x'] as num?)?.toInt() ?? clampedX;
      final cy = (chunk['center_y'] as num?)?.toInt() ?? clampedY;
      final rad = (chunk['radius'] as num?)?.toInt() ?? _radius;
      final size = (chunk['map_size'] as num?)?.toInt() ?? _mapSize;
      final region = (chunk['region'] as String?) ??
          WorldMapViewport.regionAt(cx, cy, size);
      final tiles = ((chunk['tiles'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      setState(() {
        _mapSize = size;
        _radius = rad;
        _region = region;
        // Clear old tiles inside this refreshed chunk before merging fresh state.
        _tilesByCoord.removeWhere((_, t) {
          final tx = (t['x'] as num?)?.toInt() ?? -999;
          final ty = (t['y'] as num?)?.toInt() ?? -999;
          return tx >= cx - rad &&
              tx <= cx + rad &&
              ty >= cy - rad &&
              ty <= cy + rad;
        });
        for (final t in tiles) {
          _tilesByCoord['${t['x']},${t['y']}'] = t;
        }
        final rect = _LoadedChunkRect(cx: cx, cy: cy, radius: rad, region: region);
        _loadedChunks[_chunkKey(cx, cy)] = rect;
        _loadedChunks[key] = rect;
        _evictDistantCache();
        _initialLoading = false;
      });
    } catch (_) {
      if (mounted && isInitial) {
        setState(() => _initialLoading = false);
      }
    } finally {
      _inFlightChunks.remove(key);
      if (mounted) {
        setState(() => _fetching = _inFlightChunks.isNotEmpty);
      }
    }
  }

  void _evictDistantCache() {
    if (_loadedChunks.length <= _maxCachedChunks) return;
    final entries = _loadedChunks.entries.toList()
      ..sort((a, b) {
        final da = (a.value.cx - _cameraX) * (a.value.cx - _cameraX) +
            (a.value.cy - _cameraY) * (a.value.cy - _cameraY);
        final db = (b.value.cx - _cameraX) * (b.value.cx - _cameraX) +
            (b.value.cy - _cameraY) * (b.value.cy - _cameraY);
        return db.compareTo(da);
      });
    final removeCount = _loadedChunks.length - (_maxCachedChunks ~/ 2);
    for (var i = 0; i < removeCount && i < entries.length; i++) {
      _loadedChunks.remove(entries[i].key);
    }
    _tilesByCoord.removeWhere((_, t) {
      final tx = (t['x'] as num?)?.toInt() ?? -999;
      final ty = (t['y'] as num?)?.toInt() ?? -999;
      return !_isPointCovered(tx, ty);
    });
  }

  void _scheduleViewportLoad({bool immediate = false}) {
    _loadDebounce?.cancel();
    if (immediate) {
      _loadVisibleChunks();
    } else {
      _loadDebounce =
          Timer(const Duration(milliseconds: 140), _loadVisibleChunks);
    }
  }

  void _loadVisibleChunks() {
    if (!mounted || _viewport.isEmpty) return;
    final bounds = WorldMapViewport.visibleBounds(
      viewport: _viewport,
      cameraX: _cameraX,
      cameraY: _cameraY,
      scale: _scale,
      mapSize: _mapSize,
      padTiles: 0,
    );
    final centers = WorldMapViewport.chunkCentersFor(
      minX: bounds.minX,
      maxX: bounds.maxX,
      minY: bounds.minY,
      maxY: bounds.maxY,
      radius: _radius,
      mapSize: _mapSize,
    );

    // Order closest to camera first and cap concurrent batch size to keep scrolling light.
    centers.sort((a, b) {
      final da = (a.$1 - _cameraX) * (a.$1 - _cameraX) +
          (a.$2 - _cameraY) * (a.$2 - _cameraY);
      final db = (b.$1 - _cameraX) * (b.$1 - _cameraX) +
          (b.$2 - _cameraY) * (b.$2 - _cameraY);
      return da.compareTo(db);
    });

    var launched = 0;
    for (final (cx, cy) in centers) {
      if (launched >= 4) break;
      final key = _chunkKey(cx, cy);
      if (_loadedChunks.containsKey(key) ||
          _inFlightChunks.contains(key) ||
          _isPointCovered(cx, cy)) {
        continue;
      }
      launched++;
      _fetchChunkAt(cx, cy);
    }
  }

  void _jumpTo(int x, int y, {bool resetZoom = false}) {
    final tx = x.clamp(0, _mapSize - 1);
    final ty = y.clamp(0, _mapSize - 1);
    _loadDebounce?.cancel();
    setState(() {
      _cameraX = tx.toDouble();
      _cameraY = ty.toDouble();
      if (resetZoom) _scale = 1.0;
    });
    _fetchChunkAt(tx, ty, force: true);
  }

  void _onScaleStart(ScaleStartDetails details) {
    _scaleStart = _scale;
    _lastFocal = details.localFocalPoint;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_viewport.isEmpty) return;
    final oldScale = _scale;
    final newScale = (_scaleStart * details.scale)
        .clamp(WorldMapViewport.minScale, WorldMapViewport.maxScale)
        .toDouble();

    final focal = details.localFocalPoint;
    final delta = focal - _lastFocal;
    _lastFocal = focal;

    final oldStep = WorldMapViewport.cellSize * oldScale;
    final newStep = WorldMapViewport.cellSize * newScale;

    // World point currently under the focal point before zoom change.
    final focalWorldX = _cameraX + (focal.dx - _viewport.width / 2) / oldStep;
    final focalWorldY = _cameraY + (focal.dy - _viewport.height / 2) / oldStep;

    // Keep that world point under the finger while zooming, and apply finger drag delta.
    var nextX = focalWorldX - (focal.dx - _viewport.width / 2) / newStep - delta.dx / newStep;
    var nextY = focalWorldY - (focal.dy - _viewport.height / 2) / newStep - delta.dy / newStep;

    nextX = nextX.clamp(0.0, (_mapSize - 1).toDouble());
    nextY = nextY.clamp(0.0, (_mapSize - 1).toDouble());

    setState(() {
      _scale = newScale;
      _cameraX = nextX;
      _cameraY = nextY;
    });
    _scheduleViewportLoad();
  }

  void _onScaleEnd(ScaleEndDetails _) {
    _scheduleViewportLoad(immediate: true);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocConsumer<CityCubit, CityState>(
      listenWhen: (a, b) =>
          b.actionError != null && b.actionError != a.actionError,
      listener: (context, state) {
        final err = state.actionError;
        if (err != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              content: Text(s.error(err.code, network: err.isNetwork)),
              backgroundColor: const Color(0xFFB33A2E),
            ));
          context.read<CityCubit>().clearActionError();
        }
      },
      builder: (context, state) {
        final city = state.city;
        if (city == null) return const SizedBox.shrink();
        final now = state.now ?? DateTime.now().toUtc();
        final region = _regionForCamera();
        final displayX = _cameraX.round().clamp(0, _mapSize - 1);
        final displayY = _cameraY.round().clamp(0, _mapSize - 1);
        final shielded = city.hasShieldAt(now);
        final unreadMail = city.badges['mail_unread'] ?? 0;

        return GameScreenScaffold(
          bgKey: 'world_map',
          scrimOpacity: 0.28,
          useSafeArea: false,
          appBar: AppBar(
            backgroundColor: AppTheme.panel,
            foregroundColor: AppTheme.ivory,
            toolbarHeight: 66,
            titleSpacing: 0,
            title: GestureDetector(
              onTap: () => _showJumpDialog(context),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GameTitleRibbon(title: s.regionName(region), height: 40),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.my_location,
                            size: 11, color: AppTheme.gold),
                        const SizedBox(width: 4),
                        Text(
                          'X $displayX · Y $displayY',
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              fontSize: 11, color: AppTheme.sand),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              // Energy pill
              Center(
                child: SizedBox(
                  width: 82,
                  child: GameResourceBar(
                    icon:
                        const Icon(Icons.bolt, size: 13, color: AppTheme.gold),
                    text: '${city.emir.energy}/${city.emir.maxEnergy}',
                  ),
                ),
              ),
              IconButton(
                tooltip: s.shield,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                constraints:
                    const BoxConstraints(minWidth: 34, minHeight: 36),
                icon: Icon(
                  shielded ? Icons.shield : Icons.shield_outlined,
                  size: 21,
                  color: shielded ? const Color(0xFF5CE1E6) : AppTheme.sand,
                ),
                onPressed: () => _showShieldDialog(context, city, now),
              ),
              IconButton(
                tooltip: s.mailTitle,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                constraints:
                    const BoxConstraints(minWidth: 34, minHeight: 36),
                icon: CountBadge(
                  count: unreadMail,
                  child: const Icon(Icons.mail_outline,
                      size: 21, color: AppTheme.gold),
                ),
                onPressed: () => showMailScreen(context),
              ),
              IconButton(
                tooltip: s.battleReports,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsetsDirectional.only(start: 4, end: 6),
                constraints:
                    const BoxConstraints(minWidth: 34, minHeight: 36),
                icon: const Icon(Icons.military_tech,
                    size: 21, color: AppTheme.gold),
                onPressed: () => showBattleScreen(context),
              ),
            ],
          ),
          body: Column(
            children: [
              if (city.marches.isNotEmpty)
                _ActiveMarchesBar(marches: city.marches, now: now),
              Expanded(
                child: _initialLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: AppTheme.gold),
                      )
                    : Stack(
                        children: [
                          Positioned.fill(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final viewport = constraints.biggest;
                                if (_viewport != viewport) {
                                  _viewport = viewport;
                                }
                                final bounds = WorldMapViewport.visibleBounds(
                                  viewport: viewport,
                                  cameraX: _cameraX,
                                  cameraY: _cameraY,
                                  scale: _scale,
                                  mapSize: _mapSize,
                                );
                                final step =
                                    WorldMapViewport.cellSize * _scale;
                                final halfW = viewport.width / 2;
                                final halfH = viewport.height / 2;

                                final visibleTiles = <Map<String, dynamic>>[];
                                for (var y = bounds.minY; y <= bounds.maxY; y++) {
                                  for (var x = bounds.minX;
                                      x <= bounds.maxX;
                                      x++) {
                                    final t = _tilesByCoord['$x,$y'];
                                    if (t != null) visibleTiles.add(t);
                                  }
                                }

                                return Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: GestureDetector(
                                    key: const Key('world_map_canvas'),
                                    behavior: HitTestBehavior.opaque,
                                    onScaleStart: _onScaleStart,
                                    onScaleUpdate: _onScaleUpdate,
                                    onScaleEnd: _onScaleEnd,
                                    child: ClipRect(
                                      child: Stack(
                                        children: [
                                          // Region backdrop
                                          Positioned.fill(
                                            child: Opacity(
                                              opacity: 0.85,
                                              child: GameAssetImage(
                                                assetPath:
                                                    GameAssetImage.mapRegion(
                                                        region),
                                                fit: BoxFit.cover,
                                                fallback:
                                                    const SizedBox.shrink(),
                                              ),
                                            ),
                                          ),
                                          // Lightweight grid for visible tiles only
                                          Positioned.fill(
                                            child: CustomPaint(
                                              painter: _VisibleGridPainter(
                                                cameraX: _cameraX,
                                                cameraY: _cameraY,
                                                step: step,
                                                minX: bounds.minX,
                                                maxX: bounds.maxX,
                                                minY: bounds.minY,
                                                maxY: bounds.maxY,
                                              ),
                                            ),
                                          ),
                                          // Only visible occupied tiles are mounted
                                          for (final tile in visibleTiles)
                                            Positioned(
                                              key: ValueKey(
                                                  'tile_${tile['x']}_${tile['y']}'),
                                              left: halfW +
                                                  ((tile['x'] as num)
                                                              .toDouble() -
                                                          _cameraX -
                                                          0.5) *
                                                      step,
                                              top: halfH +
                                                  ((tile['y'] as num)
                                                              .toDouble() -
                                                          _cameraY -
                                                          0.5) *
                                                      step,
                                              width: step,
                                              height: step,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(2),
                                                child: _TileCell(
                                                  x: (tile['x'] as num).toInt(),
                                                  y: (tile['y'] as num).toInt(),
                                                  tile: tile,
                                                  onTap: () => _openTileSheet(
                                                      context, city, tile),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          if (_fetching)
                            const PositionedDirectional(
                              top: 10,
                              end: 10,
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.gold,
                                ),
                              ),
                            ),
                          // My City button (re-center)
                          PositionedDirectional(
                            bottom: 14,
                            start: 14,
                            child: GameButton(
                              label: '${s.mapMyCity} (${city.x},${city.y})',
                              icon: Icons.home,
                              height: 42,
                              onTap: () =>
                                  _jumpTo(city.x, city.y, resetZoom: true),
                            ),
                          ),
                          // Coordinate jump button
                          PositionedDirectional(
                            bottom: 14,
                            end: 14,
                            child: GameButton(
                              label: s.mapJumpCoords,
                              icon: Icons.my_location,
                              height: 42,
                              onTap: () => _showJumpDialog(context),
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showJumpDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => _CoordJumpDialog(
        initialX: _cameraX.round().clamp(0, _mapSize - 1),
        initialY: _cameraY.round().clamp(0, _mapSize - 1),
        maxCoord: _mapSize - 1,
        onJump: (x, y) => _jumpTo(x, y),
      ),
    );
  }

  void _showShieldDialog(BuildContext context, City city, DateTime now) {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final shielded = city.hasShieldAt(now);

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => GameDialog(
        title: s.shield,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (shielded)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '${s.shieldActive}: ${AppStrings.clock(city.shieldUntil!.difference(now))}',
                  style: const TextStyle(
                    color: Color(0xFF5CE1E6),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            for (final tier in const [
              ('8h', 150),
              ('24h', 350),
              ('3d', 800),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GameButton(
                  label: '${s.shieldTier(tier.$1)} · ${tier.$2} ${s.gold}',
                  leading: const CurrencyIcon.gold(),
                  height: 42,
                  onTap: () {
                    Navigator.of(dialogCtx).pop();
                    cubit.activateShield(tier.$1).then((_) {
                      if (mounted) {
                        _fetchChunkAt(
                          _cameraX.round(),
                          _cameraY.round(),
                          force: true,
                        );
                      }
                    });
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _openTileSheet(
    BuildContext context,
    City city,
    Map<String, dynamic> tile,
  ) {
    final type = tile['type'] as String;
    final cityInfo = tile['city'] as Map<String, dynamic>?;
    if (type == 'city' && (cityInfo?['is_mine'] == true)) {
      Navigator.of(context).pop();
      return;
    }

    final cubit = context.read<CityCubit>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _TileActionSheet(
          city: city,
          tile: tile,
          onDispatched: () => _fetchChunkAt(
            _cameraX.round(),
            _cameraY.round(),
            force: true,
          ),
        ),
      ),
    );
  }
}

class _ActiveMarchesBar extends StatelessWidget {
  const _ActiveMarchesBar({required this.marches, required this.now});

  final List<MarchInfo> marches;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Container(
      width: double.infinity,
      color: const Color(0xFF101923),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final m in marches)
              Container(
                margin: const EdgeInsetsDirectional.only(end: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B2B3A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: m.status == 'returning'
                        ? const Color(0xFF6BC47D)
                        : AppTheme.gold,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      m.status == 'returning'
                          ? Icons.keyboard_return
                          : Icons.directions_run,
                      size: 15,
                      color: m.status == 'returning'
                          ? const Color(0xFF6BC47D)
                          : AppTheme.gold,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${s.marchPurpose(m.purpose)} (${m.toX},${m.toY}) · ${s.marchStatus(m.status)} ${AppStrings.clock(m.leftAt(now))}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.ivory,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Paints only the subtle ground cells visible inside the current viewport.
class _VisibleGridPainter extends CustomPainter {
  const _VisibleGridPainter({
    required this.cameraX,
    required this.cameraY,
    required this.step,
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
  });

  final double cameraX;
  final double cameraY;
  final double step;
  final int minX;
  final int maxX;
  final int minY;
  final int maxY;

  @override
  void paint(Canvas canvas, Size size) {
    final evenPaint = Paint()..color = const Color(0x1F000000);
    final oddPaint = Paint()..color = const Color(0x0F000000);
    final halfW = size.width / 2;
    final halfH = size.height / 2;
    final r = Radius.circular((step * 0.1).clamp(3.0, 6.0));

    for (var y = minY; y <= maxY; y++) {
      final top = halfH + (y - cameraY - 0.5) * step + 2;
      for (var x = minX; x <= maxX; x++) {
        final left = halfW + (x - cameraX - 0.5) * step + 2;
        final rect = Rect.fromLTWH(left, top, step - 4, step - 4);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, r),
          ((x + y) % 2 == 0) ? evenPaint : oddPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_VisibleGridPainter old) =>
      old.cameraX != cameraX ||
      old.cameraY != cameraY ||
      old.step != step ||
      old.minX != minX ||
      old.maxX != maxX ||
      old.minY != minY ||
      old.maxY != maxY;
}

class _TileCell extends StatelessWidget {
  const _TileCell({
    required this.x,
    required this.y,
    required this.tile,
    this.onTap,
  });

  final int x;
  final int y;
  final Map<String, dynamic>? tile;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (tile == null) {
      return Container(
        decoration: BoxDecoration(
          color: ((x + y) % 2 == 0)
              ? const Color(0x1F000000)
              : const Color(0x0F000000),
          borderRadius: BorderRadius.circular(6),
        ),
      );
    }

    final type = tile!['type'] as String;
    final lvl = (tile!['level'] as num?)?.toInt() ?? 1;
    final data = (tile!['data'] as Map?) ?? const {};
    final city = tile!['city'] as Map<String, dynamic>?;

    Color bg = const Color(0xFF2B4230);
    Color border = Colors.white24;
    IconData icon = Icons.terrain;
    Color iconColor = AppTheme.ivory;
    String label = 'Lv$lvl';

    String? tileAsset;
    if (type == 'city') {
      final isMine = city?['is_mine'] == true;
      bg = isMine ? const Color(0xFF3E3114) : const Color(0xFF3D1E22);
      border = isMine ? AppTheme.gold : const Color(0xFFE06D6D);
      icon = Icons.account_balance;
      iconColor = isMine ? AppTheme.gold : const Color(0xFFFFA5A5);
      label = (city?['name'] as String?) ?? 'City';
      tileAsset = GameAssetImage.mapTile('city_castle');
    } else if (type == 'resource') {
      final res = (data['resource'] as String?) ?? 'wheat';
      bg = const Color(0xFF1F3834);
      border = const Color(0xFF56A994);
      icon = switch (res) {
        'wheat' => Icons.grass,
        'wood' => Icons.park,
        'stone' => Icons.landscape,
        _ => Icons.diamond,
      };
      iconColor = switch (res) {
        'wheat' => const Color(0xFFF3CF7A),
        'wood' => const Color(0xFF8CD17D),
        'stone' => const Color(0xFFB5C4D0),
        _ => const Color(0xFFFFD166),
      };
      tileAsset = GameAssetImage.mapTile(res);
    } else if (type == 'enemy') {
      bg = const Color(0xFF3B1F1B);
      border = const Color(0xFFD96B43);
      icon = Icons.local_fire_department;
      iconColor = const Color(0xFFFF9F68);
      tileAsset = GameAssetImage.mapEnemy(
        (data['enemy_key'] as String?) ?? 'bandits',
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: bg.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border, width: 1.4),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // The picture fills the cell; its label sits on the lower edge.
            Positioned.fill(
              bottom: 6,
              child: tileAsset != null
                  ? GameAssetImage(
                      assetPath: tileAsset,
                      fallback: Icon(icon, size: 22, color: iconColor),
                    )
                  : Icon(icon, size: 22, color: iconColor),
            ),
            Positioned(
              bottom: 1,
              left: 1,
              right: 1,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xB3101923),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ivory,
                    ),
                  ),
                ),
              ),
            ),
            if (city?['shielded'] == true)
              const Positioned(
                top: 2,
                right: 2,
                child: Icon(Icons.shield, size: 12, color: Color(0xFF5CE1E6)),
              ),
          ],
        ),
      ),
    );
  }
}

class _TileActionSheet extends StatefulWidget {
  const _TileActionSheet({
    required this.city,
    required this.tile,
    required this.onDispatched,
  });

  final City city;
  final Map<String, dynamic> tile;
  final VoidCallback onDispatched;

  @override
  State<_TileActionSheet> createState() => _TileActionSheetState();
}

class _TileActionSheetState extends State<_TileActionSheet> {
  final Map<String, int> _selected = {};
  String _formation = 'balanced';
  int? _heroId;

  @override
  void initState() {
    super.initState();
    for (final t in widget.city.troops) {
      if (t.count > 0) {
        _selected['${t.type}:${t.tier}'] = t.count;
      }
    }
  }

  List<Map<String, dynamic>> _troopPayload() {
    final out = <Map<String, dynamic>>[];
    for (final entry in _selected.entries) {
      if (entry.value <= 0) continue;
      final parts = entry.key.split(':');
      out.add({
        'type': parts[0],
        'tier': int.parse(parts[1]),
        'count': entry.value,
      });
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final tile = widget.tile;
    final type = tile['type'] as String;
    final x = (tile['x'] as num).toInt();
    final y = (tile['y'] as num).toInt();
    final lvl = (tile['level'] as num?)?.toInt() ?? 1;
    final data = (tile['data'] as Map?) ?? const {};
    final targetCity = tile['city'] as Map<String, dynamic>?;

    final purpose = switch (type) {
      'resource' => 'gather',
      'enemy' => 'attack_pve',
      _ => 'attack_city',
    };

    String title;
    String subtitle;
    if (type == 'resource') {
      final resKey = (data['resource'] as String?) ?? 'wheat';
      title = '${s.resource(resKey)} · ${s.level} $lvl';
      subtitle = 'X $x · Y $y · ${tile['remaining'] ?? 0}';
    } else if (type == 'enemy') {
      final enemyKey = (data['enemy_key'] as String?) ?? 'bandits';
      title = '${s.enemyName(enemyKey)} · ${s.level} $lvl';
      subtitle = 'X $x · Y $y · ⚡ ${widget.city.rules.pveEnergyCost}';
    } else {
      title = (targetCity?['name'] as String?) ?? 'City';
      subtitle = 'X $x · Y $y · ${s.power}: ${targetCity?['power'] ?? 0}';
    }

    final availableTroops =
        widget.city.troops.where((t) => t.count > 0).toList();
    final recruitedHeroes = widget.city.heroes.roster
        .where((h) => h.recruited && h.id != null)
        .toList();

    return SafeArea(
      child: GamePanel(
        margin: const EdgeInsets.fromLTRB(6, 0, 6, 6),
        padding: const EdgeInsets.fromLTRB(26, 26, 26, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: GameTitleRibbon(title: title),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.sand),
              ),
              const SizedBox(height: 12),
              if (type == 'city') ...[
                GameButton(
                  label: s.scout,
                  icon: Icons.visibility,
                  onTap: () async {
                    final cubit = context.read<CityCubit>();
                    final report =
                        await cubit.scoutTile((tile['id'] as num).toInt());
                    if (!context.mounted || report == null) return;
                    Navigator.of(context).pop();
                    showDialog<void>(
                      context: context,
                      builder: (_) => GameDialog(
                        title: s.scoutReport,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${report['city_name']}',
                              style: const TextStyle(
                                color: AppTheme.gold,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text('${s.palaceLevel}: ${report['palace_level']}'),
                            Text('${s.power}: ${report['power']}'),
                            Text('${s.totalTroops}: ${report['total_troops']}'),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                if (targetCity?['id'] case final num cityId)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFFF9A90),
                    ),
                    icon: const Icon(Icons.block, size: 16),
                    label: Text(s.blockPlayer),
                    onPressed: () => blockPlayerFlow(
                      context,
                      cityId: cityId.toInt(),
                      cityName: title,
                    ),
                  ),
                const SizedBox(height: 10),
              ],
              if (availableTroops.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: RequirementLine(
                    icon: Icons.groups,
                    text: s.noTroopsYet,
                    to: CityDestination.train,
                  ),
                )
              else ...[
                for (final t in availableTroops) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.troop(t.type)} T${t.tier} (${_selected['${t.type}:${t.tier}'] ?? 0}/${t.count})',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: (_selected['${t.type}:${t.tier}'] ?? 0).toDouble(),
                    min: 0,
                    max: t.count.toDouble(),
                    divisions: t.count > 1 ? t.count : 1,
                    activeColor: AppTheme.gold,
                    onChanged: (v) => setState(
                      () => _selected['${t.type}:${t.tier}'] = v.round(),
                    ),
                  ),
                ],
                if (purpose != 'gather') ...[
                  const SizedBox(height: 6),
                  Builder(
                    builder: (context) {
                      var totalSel = 0;
                      var siegeSel = 0;
                      _selected.forEach((key, qty) {
                        totalSel += qty;
                        if (key.startsWith('siege:')) {
                          siegeSel += qty;
                        }
                      });
                      if (siegeSel <= 0 || totalSel <= 0) {
                        return const SizedBox.shrink();
                      }
                      final ratio = siegeSel / totalSel;
                      final pct = (ratio * 100).round();
                      final barColor = ratio <= 0.25
                          ? const Color(0xFF56AD5E)
                          : ratio <= 0.35
                              ? const Color(0xFFE9A825)
                              : const Color(0xFFD9534F);
                      return GamePanel.card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.precision_manufacturing,
                                    size: 16, color: barColor),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    s.siegeRatioLabel(pct),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: barColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            GameProgressBar(
                              value: ratio.clamp(0.0, 1.0),
                              fillColor: barColor,
                            ),
                            const SizedBox(height: 5),
                            Text(
                              s.siegeOptimalHint,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.sand,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final f in const [
                        'balanced',
                        'shield_wall',
                        'spearhead',
                        'skirmish',
                      ])
                        GameChip(
                          label: s.formationName(f),
                          selected: _formation == f,
                          onTap: () => setState(() => _formation = f),
                        ),
                    ],
                  ),
                  if (recruitedHeroes.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        GameChip(
                          label: s.noHeroSelected,
                          selected: _heroId == null,
                          onTap: () => setState(() => _heroId = null),
                        ),
                        for (final h in recruitedHeroes)
                          GameChip(
                            label: '${s.hero(h.key)} (${s.level} ${h.level})',
                            selected: _heroId == h.id,
                            onTap: () => setState(() => _heroId = h.id),
                          ),
                      ],
                    ),
                  ],
                ],
                const SizedBox(height: 14),
                GameButton(
                  label: '${s.dispatchMarch} · ${s.marchPurpose(purpose)}',
                  icon: Icons.send,
                  onTap: () async {
                    final troops = _troopPayload();
                    if (troops.isEmpty) return;
                    final cubit = context.read<CityCubit>();
                    final ok = await cubit.dispatchMarch(
                      toX: x,
                      toY: y,
                      purpose: purpose,
                      troops: troops,
                      formation: _formation,
                      heroId: _heroId,
                    );
                    if (!context.mounted) return;
                    if (ok) {
                      Navigator.of(context).pop();
                      widget.onDispatched();
                    }
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CoordJumpDialog extends StatefulWidget {
  const _CoordJumpDialog({
    required this.initialX,
    required this.initialY,
    required this.maxCoord,
    required this.onJump,
  });

  final int initialX;
  final int initialY;
  final int maxCoord;
  final void Function(int x, int y) onJump;

  @override
  State<_CoordJumpDialog> createState() => _CoordJumpDialogState();
}

class _CoordJumpDialogState extends State<_CoordJumpDialog> {
  late final TextEditingController _xCtrl =
      TextEditingController(text: '${widget.initialX}');
  late final TextEditingController _yCtrl =
      TextEditingController(text: '${widget.initialY}');
  String? _error;

  @override
  void dispose() {
    _xCtrl.dispose();
    _yCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return GameDialog(
      title: s.mapJumpTitle,
      actions: [
        GameButton(
          label: s.mapJumpGo,
          icon: Icons.my_location,
          variant: GameButtonVariant.green,
          onTap: () {
            final x = int.tryParse(_xCtrl.text.trim());
            final y = int.tryParse(_yCtrl.text.trim());
            if (x == null ||
                y == null ||
                x < 0 ||
                x > widget.maxCoord ||
                y < 0 ||
                y > widget.maxCoord) {
              setState(() => _error = s.mapJumpInvalid(widget.maxCoord));
              return;
            }
            Navigator.of(context).pop();
            widget.onJump(x, y);
          },
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('map_coord_x'),
                  controller: _xCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'X'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const Key('map_coord_y'),
                  controller: _yCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'Y'),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(
                color: Color(0xFFFF9A90),
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
