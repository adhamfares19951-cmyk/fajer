import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../reinforcement/data/reinforcement_repository.dart';
import '../../rally/view/open_rally_sheet.dart';
import '../../reinforcement/view/send_reinforcement_sheet.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/city_destination.dart';
import '../data/guide_step.dart';
import 'battle_screen.dart';
import 'block_player.dart';
import 'count_badge.dart';
import 'guide_spotlight.dart';
import 'last_chat_strip.dart';
import 'mail_screen.dart';
import 'player_profile_dialog.dart';
import 'requirement_line.dart';
import 'shield_dialog.dart';
import 'troop_count_field.dart';
import 'world_map_iso.dart';
import 'world_map_view.dart';

export 'world_map_view.dart' show WorldMapViewport;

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

class _LoadedChunkRect {
  const _LoadedChunkRect({
    required this.cx,
    required this.cy,
    required this.radius,
  });

  final int cx;
  final int cy;
  final int radius;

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

  final _art = MapArtCache();

  /// Tiles sent by the server, by `(x, y)`.
  final Map<(int, int), Map<String, dynamic>> _tiles = {};
  final Map<String, _LoadedChunkRect> _loadedChunks = {};
  final Set<String> _inFlightChunks = {};

  bool _initialLoading = true;
  bool _fetching = false;
  int _mapSize = 500;
  int _radius = 6;

  double _cameraX = 250.0;
  double _cameraY = 250.0;
  double _scale = WorldMapViewport.startScale;

  /// The target whose buttons are open.
  (int, int)? _selected;

  /// Last scene built, reused until the camera crosses a tile or new tiles arrive.
  List<MapSceneItem> _scene = const [];
  Object? _sceneKey;
  int _tilesVersion = 0;

  // Pinch-zoom & drag tracking
  double _scaleStart = WorldMapViewport.startScale;
  Offset _lastFocal = Offset.zero;
  Size _viewport = Size.zero;
  Timer? _loadDebounce;

  // Map search state (Batch 17)
  bool _searchOpen = false;
  String _searchType = 'enemy';
  String? _searchResource;
  int _searchLevel = 1;
  bool _searching = false;
  List<MapSearchResult> _searchResults = const [];
  int _searchIndex = 0;
  String? _searchNotice;

  Future<void> _runSearch(BuildContext context) async {
    final s = AppStrings.of(context);
    setState(() {
      _searching = true;
      _searchNotice = null;
    });
    final results = await context.read<CityCubit>().searchMap(
          type: _searchType,
          level: _searchLevel,
          resource: _searchType == 'resource' ? _searchResource : null,
        );
    if (!mounted) return;
    if (results.isEmpty) {
      setState(() {
        _searching = false;
        _searchResults = const [];
        _searchIndex = 0;
        _searchNotice = s.mapSearchEmpty;
      });
      return;
    }
    setState(() {
      _searching = false;
      _searchResults = results;
      _searchIndex = 0;
      _searchNotice = null;
    });
    _jumpTo(results.first.x, results.first.y);
  }

  void _nextSearchResult() {
    if (_searchResults.isEmpty) return;
    final next = (_searchIndex + 1) % _searchResults.length;
    setState(() => _searchIndex = next);
    _jumpTo(_searchResults[next].x, _searchResults[next].y);
  }

  Future<void> _openFavoritesSheet(BuildContext context) async {
    final cubit = context.read<CityCubit>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _MapFavoritesSheet(
          currentX: _cameraX.round().clamp(0, _mapSize - 1),
          currentY: _cameraY.round().clamp(0, _mapSize - 1),
          onJump: (x, y) {
            Navigator.of(context).pop();
            _jumpTo(x, y);
          },
        ),
      ),
    );
  }

  Widget _buildSearchBar(BuildContext context, AppStrings s) {
    return Container(
      width: double.infinity,
      color: const Color(0xFF13202D),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GameChip(
                label: s.mapSearchEnemy,
                selected: _searchType == 'enemy',
                onTap: () => setState(() {
                  _searchType = 'enemy';
                  _searchResults = const [];
                  _searchNotice = null;
                }),
              ),
              GameChip(
                label: s.mapSearchResource,
                selected: _searchType == 'resource',
                onTap: () => setState(() {
                  _searchType = 'resource';
                  _searchResults = const [];
                  _searchNotice = null;
                }),
              ),
              GameChip(
                key: const ValueKey('map_search_chip_big_raider_camp'),
                label: s.mapSearchBigRaiderCamp,
                selected: _searchType == 'big_raider_camp',
                onTap: () => setState(() {
                  _searchType = 'big_raider_camp';
                  _searchLevel = _searchLevel.clamp(1, 5);
                  _searchResults = const [];
                  _searchNotice = null;
                }),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.remove_circle_outline,
                        size: 18, color: AppTheme.gold),
                    onPressed: _searchLevel > 1
                        ? () => setState(() => _searchLevel--)
                        : null,
                  ),
                  Text(
                    '${s.level} ${AppStrings.ltr('$_searchLevel')}',
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add_circle_outline,
                        size: 18, color: AppTheme.gold),
                    onPressed: _searchLevel < 10
                        ? () => setState(() => _searchLevel++)
                        : null,
                  ),
                ],
              ),
              GameButton(
                label: s.mapSearchGo,
                height: 32,
                busy: _searching,
                onTap: _searching ? null : () => _runSearch(context),
              ),
              if (_searchResults.length > 1)
                GameButton(
                  label:
                      '${s.mapSearchNext} (${AppStrings.ltr('${_searchIndex + 1}/${_searchResults.length}')})',
                  variant: GameButtonVariant.green,
                  height: 32,
                  onTap: _nextSearchResult,
                ),
            ],
          ),
          if (_searchType == 'resource') ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                GameChip(
                  label: s.mapSearchAllResources,
                  selected: _searchResource == null,
                  onTap: () => setState(() => _searchResource = null),
                ),
                for (final res in const [
                  'wheat',
                  'wood',
                  'stone',
                  'dinar',
                  'iron',
                ])
                  GameChip(
                    label: s.resource(res),
                    selected: _searchResource == res,
                    onTap: () => setState(() => _searchResource = res),
                  ),
              ],
            ),
          ],
          if (_searchNotice != null) ...[
            const SizedBox(height: 6),
            Text(
              _searchNotice!,
              style: const TextStyle(
                color: Color(0xFFFFB0A8),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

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
    _art.dispose();
    super.dispose();
  }

  String _chunkKey(int cx, int cy) => '$cx,$cy';

  bool _isPointCovered(int x, int y) =>
      _loadedChunks.values.any((r) => r.contains(x, y));

  String _regionForCamera() => WorldMapViewport.regionAt(
        _cameraX.round().clamp(0, _mapSize - 1),
        _cameraY.round().clamp(0, _mapSize - 1),
        _mapSize,
      );

  Rect get _worldRect => WorldMapViewport.worldRect(
        viewport: _viewport,
        cameraX: _cameraX,
        cameraY: _cameraY,
        scale: _scale,
      );

  Offset _screenOf(int x, int y) => WorldMapViewport.toScreen(
        x: x.toDouble(),
        y: y.toDouble(),
        viewport: _viewport,
        cameraX: _cameraX,
        cameraY: _cameraY,
        scale: _scale,
      );

  List<MapSceneItem> _sceneInView() {
    // Tall pictures reach into the screen from tiles just outside it.
    final bounds = WorldMapViewport.tilesCovering(
      _worldRect.inflate(MapSceneItem.targetSize * 0.8),
      _mapSize,
    );
    final key = (bounds, _tilesVersion, _mapSize);
    if (key != _sceneKey) {
      _sceneKey = key;
      _scene = buildMapScene(
        bounds: bounds,
        tileAt: (x, y) => _tiles[(x, y)],
        mapSize: _mapSize,
      );
    }
    return _scene;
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

    if (!force &&
        (_loadedChunks.containsKey(key) || _inFlightChunks.contains(key))) {
      return;
    }
    _inFlightChunks.add(key);
    var loaded = false;
    if (mounted) {
      setState(() {
        if (isInitial) _initialLoading = true;
        _fetching = true;
      });
    }

    try {
      final chunk = await context
          .read<CityCubit>()
          .fetchMapChunk(x: clampedX, y: clampedY);
      if (!mounted) return;
      final cx = (chunk['center_x'] as num?)?.toInt() ?? clampedX;
      final cy = (chunk['center_y'] as num?)?.toInt() ?? clampedY;
      final rad = (chunk['radius'] as num?)?.toInt() ?? _radius;
      final size = (chunk['map_size'] as num?)?.toInt() ?? _mapSize;
      final tiles = ((chunk['tiles'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      setState(() {
        _mapSize = size;
        _radius = rad;
        _tilesVersion++;
        // Clear old tiles inside this refreshed chunk before merging fresh state.
        final rect = _LoadedChunkRect(cx: cx, cy: cy, radius: rad);
        _tiles.removeWhere((at, _) => rect.contains(at.$1, at.$2));
        for (final t in tiles) {
          _tiles[((t['x'] as num).toInt(), (t['y'] as num).toInt())] = t;
        }
        if (_selected != null && !_tiles.containsKey(_selected)) {
          _selected = null;
        }
        _loadedChunks[_chunkKey(cx, cy)] = rect;
        _loadedChunks[key] = rect;
        _evictDistantCache();
        _initialLoading = false;
      });
      loaded = true;
    } catch (_) {
      if (mounted && isInitial) {
        setState(() => _initialLoading = false);
      }
    } finally {
      _inFlightChunks.remove(key);
      if (mounted) {
        setState(() => _fetching = _inFlightChunks.isNotEmpty);
        // Keep going until the whole screen is filled; a failure waits for the next move.
        if (loaded) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _loadVisibleChunks());
        }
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
    _tiles.removeWhere((at, _) => !_isPointCovered(at.$1, at.$2));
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
    final centers = WorldMapViewport.chunkCentersFor(
      world: _worldRect,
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

    for (final (cx, cy) in centers) {
      if (_inFlightChunks.length >= 4) break;
      // Skips the ones already loaded or on their way.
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
      _selected = null;
      if (resetZoom) _scale = WorldMapViewport.startScale;
    });
    _fetchChunkAt(tx, ty, force: true);
  }

  void _onScaleStart(ScaleStartDetails details) {
    _scaleStart = _scale;
    _lastFocal = details.localFocalPoint;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_viewport.isEmpty) return;
    final newScale = (_scaleStart * details.scale)
        .clamp(WorldMapViewport.minScale, WorldMapViewport.maxScale)
        .toDouble();

    // The spot of the map that was under the finger stays under it.
    final centre = _viewport.center(Offset.zero);
    final held = WorldMapIso.gridToIso(_cameraX, _cameraY) +
        (_lastFocal - centre) / _scale;
    _lastFocal = details.localFocalPoint;
    final camera =
        WorldMapIso.isoToGrid(held - (_lastFocal - centre) / newScale);

    setState(() {
      _scale = newScale;
      _cameraX = camera.dx.clamp(0.0, _mapSize - 1.0);
      _cameraY = camera.dy.clamp(0.0, _mapSize - 1.0);
    });
    _scheduleViewportLoad();
  }

  void _onTapUp(TapUpDetails details) {
    final world = _worldRect.topLeft + details.localPosition / _scale;
    final item = mapItemAt(_sceneInView(), world);
    setState(() => _selected = item == null ? null : (item.x, item.y));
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
        // An open target sheet covers the snack bar, so it shows the error itself.
        if (err != null && !_tileSheetOpen) {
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
                tooltip: s.mapSearch,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                icon: Icon(
                  Icons.search,
                  size: 21,
                  color: _searchOpen ? AppTheme.gold : AppTheme.sand,
                ),
                onPressed: () => setState(() => _searchOpen = !_searchOpen),
              ),
              IconButton(
                tooltip: s.mapFavorites,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                icon: const Icon(Icons.star_outline,
                    size: 21, color: AppTheme.gold),
                onPressed: () => _openFavoritesSheet(context),
              ),
              IconButton(
                tooltip: s.shield,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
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
                constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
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
                constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                icon: const Icon(Icons.military_tech,
                    size: 21, color: AppTheme.gold),
                onPressed: () => showBattleScreen(context),
              ),
            ],
          ),
          body: Column(
            children: [
              if (_searchOpen) _buildSearchBar(context, s),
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
                                return _canvas(context, city, now);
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
              SafeArea(
                top: false,
                child: LastChatStrip(alliance: city.alliance),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _canvas(BuildContext context, City city, DateTime now) {
    final s = AppStrings.of(context);
    final scene = _sceneInView();
    final selected = _selected == null ? null : _tiles[_selected];
    final prey = GuideStep.waitsAt(city, 'map') ? _nearestBandits(city) : null;

    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned.fill(
          child: GestureDetector(
            key: const Key('world_map_canvas'),
            behavior: HitTestBehavior.opaque,
            onScaleStart: _onScaleStart,
            onScaleUpdate: _onScaleUpdate,
            onScaleEnd: _onScaleEnd,
            onTapUp: _onTapUp,
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: WorldMapPainter(
                  art: _art,
                  scene: scene,
                  cameraX: _cameraX,
                  cameraY: _cameraY,
                  scale: _scale,
                  mapSize: _mapSize,
                  selected: _selected,
                  marches: city.marches,
                  now: now,
                  reducedMotion: GameAudio.instance.reducedMotion,
                  describe: (item) => _targetName(s, item.tile!),
                  onSelect: (item) =>
                      setState(() => _selected = (item.x, item.y)),
                ),
              ),
            ),
          ),
        ),
        if (prey != null && prey != _selected) _guideArrowTo(prey),
        if (selected != null)
          ..._targetButtons(context, city, now, selected,
              guided: prey == _selected),
      ],
    );
  }

  /// The camp the new-player guide sends the first march to.
  (int, int)? _nearestBandits(City city) {
    (int, int)? best;
    var bestDistance = 1 << 30;
    for (final MapEntry(key: at, value: tile) in _tiles.entries) {
      if (tile['type'] != 'enemy' ||
          (tile['data'] as Map?)?['enemy_key'] != 'bandits') {
        continue;
      }
      // The weakest camp first, then the closest.
      final distance = ((tile['level'] as num?)?.toInt() ?? 1) * 100000 +
          (at.$1 - city.x).abs() +
          (at.$2 - city.y).abs();
      if (distance < bestDistance) {
        bestDistance = distance;
        best = at;
      }
    }
    return best;
  }

  Widget _guideArrowTo((int, int) target) {
    const half = 24.0;
    final base = _screenOf(target.$1, target.$2);
    final above =
        base - Offset(0, MapSceneItem.targetSize * _scale * 0.6 + half);
    final at = Offset(
      above.dx.clamp(half + 6, math.max(half + 6, _viewport.width - half - 6)),
      above.dy.clamp(half + 6, math.max(half + 6, _viewport.height - 90)),
    );
    final away = base - at;
    return Positioned(
      key: const Key('guide_map_arrow'),
      left: at.dx - half,
      top: at.dy - half,
      width: half * 2,
      height: half * 2,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selected = target),
        child: Center(
          child: BouncingGuideArrow(
            angle: at == above ? 0 : math.atan2(-away.dx, away.dy),
          ),
        ),
      ),
    );
  }

  /// Name plate over the chosen target and round buttons under it.
  List<Widget> _targetButtons(
    BuildContext context,
    City city,
    DateTime now,
    Map<String, dynamic> tile, {
    required bool guided,
  }) {
    final s = AppStrings.of(context);
    final info = tile['city'] as Map?;
    void march() => _openTileSheet(context, city, tile);

    final targetPalace = (info?['palace_level'] as num?)?.toInt() ?? 1;
    final palaceTooLow = tile['type'] == 'city' &&
        info?['is_mine'] != true &&
        info?['is_ally'] != true &&
        (city.palaceLevel - targetPalace) >= city.rules.pvpMaxPalaceGap;

    void showPalaceGapNotice() {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(s.error('target_palace_too_low')),
          backgroundColor: const Color(0xFFB33A2E),
        ));
    }

    void openRally(String targetType) {
      showOpenRallySheet(
        context,
        targetType: targetType,
        toX: (tile['x'] as num).toInt(),
        toY: (tile['y'] as num).toInt(),
        targetTitle: _targetName(s, tile),
        targetLevel: (tile['level'] as num?)?.toInt(),
      );
    }

    final actions = <(IconData, String, Color, VoidCallback)>[
      if (tile['type'] == 'resource')
        (Icons.shopping_basket, s.get('map_gather'), const Color(0xFF3E8347), march)
      else if (tile['type'] == 'enemy')
        (Icons.gavel, s.get('map_attack'), const Color(0xFFA93A2D), march)
      else if (tile['type'] == 'big_raider_camp') ...[
        if (city.alliance != null)
          (
            Icons.campaign,
            s.mapActionRally,
            const Color(0xFFA93A2D),
            () => openRally('big_raider_camp'),
          )
        else
          (
            Icons.campaign,
            s.mapActionRally,
            const Color(0xFF56606B),
            () => ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(s.warNoAllianceMessage))),
          ),
      ] else if (info?['is_mine'] == true) ...[
        (
          Icons.home,
          s.get('map_enter'),
          const Color(0xFFB3741A),
          () => Navigator.of(context).pop(),
        ),
        (
          Icons.shield,
          s.shield,
          const Color(0xFF2D769C),
          () => _showShieldDialog(context, city, now),
        ),
      ] else ...[
        if (info?['is_ally'] == true && info?['id'] is num)
          (
            Icons.shield_outlined,
            s.reinforceTitle,
            const Color(0xFF3E8347),
            () => showSendReinforcementSheet(
                  context,
                  targetCityId: (info!['id'] as num).toInt(),
                  targetCityName: _targetName(s, tile),
                ),
          ),
        (
          Icons.visibility,
          s.scout,
          const Color(0xFF2D769C),
          () => _scout(context, tile),
        ),
        if (info?['is_ally'] != true)
          (
            Icons.gavel,
            s.get('map_attack'),
            palaceTooLow ? const Color(0xFF56606B) : const Color(0xFFA93A2D),
            palaceTooLow ? showPalaceGapNotice : march,
          ),
        if (info?['is_ally'] != true && city.alliance != null)
          (
            Icons.campaign,
            s.mapActionRally,
            palaceTooLow ? const Color(0xFF56606B) : const Color(0xFFB35A1A),
            palaceTooLow ? showPalaceGapNotice : () => openRally('city'),
          ),
        if (info?['id'] case final num cityId) ...[
          (
            Icons.person,
            s.get('player_profile'),
            const Color(0xFFB3741A),
            () => showPlayerProfile(
                  context,
                  cityId: cityId.toInt(),
                  cityName: _targetName(s, tile),
                ),
          ),
          (
            Icons.block,
            s.blockPlayer,
            const Color(0xFF56606B),
            () => blockPlayerFlow(
                  context,
                  cityId: cityId.toInt(),
                  cityName: _targetName(s, tile),
                ),
          ),
        ],
      ],
    ];

    // Five buttons must still fit a narrow phone.
    final width = math.min(74.0, (_viewport.width - 12) / actions.length);
    const height = 82.0;
    final target = _screenOf(_selected!.$1, _selected!.$2);
    final size = MapSceneItem.targetSize * _scale;
    final row = actions.length * width;
    final left = (target.dx - row / 2)
        .clamp(6.0, math.max(6.0, _viewport.width - row - 6));
    final top = (target.dy + size * 0.23 + 18)
        .clamp(6.0, math.max(6.0, _viewport.height - height - 64));
    const plate = 230.0;

    return [
      Positioned(
        left: (target.dx - plate / 2)
            .clamp(6.0, math.max(6.0, _viewport.width - plate - 6)),
        top: (target.dy - size * 0.72 - 44)
            .clamp(6.0, math.max(6.0, _viewport.height - 200)),
        width: plate,
        child: IgnorePointer(
          child: Center(
            child: _TargetPlate(
              title: _targetName(s, tile),
              subtitle: _targetFacts(s, city, tile),
            ),
          ),
        ),
      ),
      for (final (i, (icon, label, color, onTap)) in actions.indexed)
        Positioned(
          // The first button sits on the reading side.
          left: left +
              (Directionality.of(context) == TextDirection.rtl
                      ? actions.length - 1 - i
                      : i) *
                  width,
          // The middle one hangs lower, following the diamond.
          top: top + (actions.length == 3 && i == 1 ? 12 : 0),
          width: width,
          height: height,
          child: Center(
            child: GuideSpotlight(
              active: guided && i == 0,
              circular: false,
              arrowOnTop: false,
              child: _MapActionButton(
                icon: icon,
                label: label,
                color: color,
                onTap: onTap,
              ),
            ),
          ),
        ),
    ];
  }

  Future<void> _scout(BuildContext context, Map<String, dynamic> tile) async {
    final s = AppStrings.of(context);
    final report =
        await context.read<CityCubit>().scoutTile((tile['id'] as num).toInt());
    if (!context.mounted || report == null) return;
    await showDialog<void>(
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
            Text('${s.power}: ${formatCount((report['power'] as num?)?.toInt() ?? 0)}'),
            Text('${s.totalTroops}: ${formatCount((report['total_troops'] as num?)?.toInt() ?? 0)}'),
          ],
        ),
      ),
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

  Future<void> _showShieldDialog(
      BuildContext context, City city, DateTime now) async {
    if (await showShieldDialog(context, city, now) && mounted) {
      _fetchChunkAt(_cameraX.round(), _cameraY.round(), force: true);
    }
  }

  bool _tileSheetOpen = false;

  void _openTileSheet(
    BuildContext context,
    City city,
    Map<String, dynamic> tile,
  ) {
    final cubit = context.read<CityCubit>();
    _tileSheetOpen = true;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _TileActionSheet(
          city: city,
          tile: tile,
          onDispatched: () {
            setState(() => _selected = null);
            _fetchChunkAt(_cameraX.round(), _cameraY.round(), force: true);
          },
        ),
      ),
    ).whenComplete(() => _tileSheetOpen = false);
  }
}

class _ActiveMarchesBar extends StatelessWidget {
  const _ActiveMarchesBar({required this.marches, required this.now});

  final List<MarchInfo> marches;
  final DateTime now;

  Future<void> _recall(BuildContext context, MarchInfo march) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final err = await cubit.recallMarch(march.id);
    if (!context.mounted) return;
    final msg = err == null
        ? s.marchRecalled
        : (err == 'already_arrived' ? s.marchAlreadyArrived : s.error(err));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _withdraw(BuildContext context, MarchInfo march) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    try {
      await context.read<ReinforcementRepository>().withdraw(march.id);
      await cubit.load();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.reinforceWithdrawn)));
    } on ApiException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(s.error(e.code, network: e.isNetwork))),
        );
    }
  }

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
              Builder(
                builder: (context) {
                  final left = m.leftAt(now);
                  final showRecall = m.canRecall && left > Duration.zero;
                  final showWithdraw = m.canWithdraw;
                  final statusText = m.isGarrisoned ||
                          (m.isRallyWaiting && left == Duration.zero)
                      ? s.marchStatus(m.status)
                      : '${s.marchStatus(m.status)} ${s.formatClock(left)}';
                  return Container(
                    margin: const EdgeInsetsDirectional.only(end: 8),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B2B3A),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: m.status == 'returning'
                            ? const Color(0xFF6BC47D)
                            : (m.isGarrisoned
                                ? const Color(0xFF4CA8E0)
                                : AppTheme.gold),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          m.status == 'returning'
                              ? Icons.keyboard_return
                              : (m.isGarrisoned
                                  ? Icons.shield
                                  : (m.isRallyWaiting
                                      ? Icons.hourglass_bottom
                                      : Icons.directions_run)),
                          size: 15,
                          color: m.status == 'returning'
                              ? const Color(0xFF6BC47D)
                              : (m.isGarrisoned
                                  ? const Color(0xFF4CA8E0)
                                  : AppTheme.gold),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${s.marchPurpose(m.purpose)} (${m.toX},${m.toY}) · $statusText',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.ivory,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (showRecall) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => _recall(context, m),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xCC9C2F27),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: const Color(0xFFFFB0A8), width: 0.8),
                              ),
                              child: Text(
                                s.marchRecall,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ] else if (showWithdraw) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => _withdraw(context, m),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xCC245B7A),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: const Color(0xFF8ED1FC), width: 0.8),
                              ),
                              child: Text(
                                s.reinforceWithdraw,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

String _targetName(AppStrings s, Map<String, dynamic> tile) {
  final data = (tile['data'] as Map?) ?? const {};
  final level = (tile['level'] as num?)?.toInt() ?? 1;
  return switch (tile['type']) {
    'resource' =>
      '${s.resource('${data['resource'] ?? 'wheat'}')} · ${s.level} $level',
    'enemy' =>
      '${s.enemyName('${data['enemy_key'] ?? 'bandits'}')} · ${s.level} $level',
    'big_raider_camp' => '${s.bigRaiderCampName} · ${s.level} $level',
    _ => '${(tile['city'] as Map?)?['name'] ?? ''}',
  };
}

String _targetFacts(AppStrings s, City city, Map<String, dynamic> tile) {
  final at = AppStrings.ltr('X ${tile['x']} · Y ${tile['y']}');
  return switch (tile['type']) {
    'resource' => '$at · ${tile['remaining'] ?? 0}',
    'enemy' => '$at · ⚡ ${city.rules.pveEnergyCost}',
    'big_raider_camp' => '$at · ⚡ ${city.rules.rallyCampEnergyCost}',
    _ => '$at · ${s.power}: ${s.exactAmount(((tile['city'] as Map?)?['power'] as num?) ?? 0)}',
  };
}

class _TargetPlate extends StatelessWidget {
  const _TargetPlate({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xE6122230),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.gold, width: 1.2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.ivory,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppTheme.sand, fontSize: 11),
            ),
          ],
        ),
      );
}

/// Round button beside a chosen target.
class _MapActionButton extends StatelessWidget {
  const _MapActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.3, -0.35),
                    radius: 0.95,
                    colors: [
                      Color.lerp(color, Colors.white, .28)!,
                      color,
                      Color.lerp(color, Colors.black, .35)!,
                    ],
                  ),
                  border: Border.all(color: const Color(0xFFF3CF7A), width: 2),
                  boxShadow: const [
                    BoxShadow(color: Color(0x99000000), blurRadius: 6),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 25),
              ),
              const SizedBox(height: 2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  color: const Color(0xE6122230),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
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

  MarchPreview? _preview;
  Timer? _previewDebounce;
  int _previewRequestId = 0;

  List<ArmyPreset> _presets = const [
    ArmyPreset(slot: 1),
    ArmyPreset(slot: 2),
    ArmyPreset(slot: 3),
  ];
  String? _presetNotice;

  /// Why the server refused the last send; cleared once the army changes.
  String? _sendError;

  String get _purpose => switch (widget.tile['type'] as String) {
        'resource' => 'gather',
        'enemy' => 'attack_pve',
        _ => 'attack_city',
      };

  @override
  void initState() {
    super.initState();
    for (final t in widget.city.troops) {
      if (t.count > 0) {
        _selected['${t.type}:${t.tier}'] = t.count;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadPresets();
      _schedulePreview(immediate: true);
    });
  }

  @override
  void dispose() {
    _previewDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadPresets() async {
    try {
      final loaded = await context.read<CityCubit>().fetchArmyPresets();
      if (!mounted || loaded.isEmpty) return;
      setState(() => _presets = loaded);
    } catch (_) {
      // Non-fatal: presets remain at default empty slots.
    }
  }

  void _schedulePreview({bool immediate = false}) {
    _previewDebounce?.cancel();
    if (_sendError != null) setState(() => _sendError = null);
    final troops = _troopPayload();
    if (troops.isEmpty) {
      setState(() => _preview = null);
      return;
    }
    Future<void> run() async {
      final reqId = ++_previewRequestId;
      final x = (widget.tile['x'] as num).toInt();
      final y = (widget.tile['y'] as num).toInt();
      MarchPreview? result;
      try {
        result = await context.read<CityCubit>().previewMarch(
              toX: x,
              toY: y,
              purpose: _purpose,
              troops: troops,
              formation: _formation,
              heroId: _heroId,
            );
      } catch (_) {
        result = null;
      }
      if (!mounted || reqId != _previewRequestId) return;
      setState(() => _preview = result);
    }

    if (immediate) {
      run();
    } else {
      _previewDebounce = Timer(const Duration(milliseconds: 280), run);
    }
  }

  void _applyPreset(ArmyPreset preset, AppStrings s) {
    if (preset.isEmpty) return;
    final availableByKey = <String, int>{
      for (final t in widget.city.troops)
        if (t.count > 0) '${t.type}:${t.tier}': t.count,
    };

    var shortage = false;
    final next = <String, int>{
      for (final key in availableByKey.keys) key: 0,
    };

    for (final stack in preset.troops) {
      final key = '${stack.type}:${stack.tier}';
      final avail = availableByKey[key] ?? 0;
      if (avail < stack.count) {
        shortage = true;
      }
      if (avail > 0) {
        next[key] = math.min(stack.count, avail);
      }
    }

    setState(() {
      _selected
        ..clear()
        ..addAll(next);
      _presetNotice = shortage ? s.armyPresetShortage : null;
    });
    _schedulePreview();
  }

  Future<void> _savePreset(int slot, AppStrings s) async {
    final troops = _troopPayload();
    if (troops.isEmpty) return;
    final updated = await context.read<CityCubit>().saveArmyPreset(
          slot: slot,
          troops: troops,
        );
    if (!mounted || updated == null) return;
    setState(() {
      _presets = updated;
      _presetNotice = '${s.armyPresetSaved} #${AppStrings.ltr('$slot')}';
    });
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

    final purpose = switch (type) {
      'resource' => 'gather',
      'enemy' => 'attack_pve',
      _ => 'attack_city',
    };
    final guided =
        purpose == 'attack_pve' && GuideStep.waitsAt(widget.city, 'map');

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
                child: GameTitleRibbon(title: _targetName(s, tile)),
              ),
              const SizedBox(height: 4),
              Text(
                _targetFacts(s, widget.city, tile),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.sand),
              ),
              const SizedBox(height: 12),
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
                // Saved army presets (تركيبات الجيش) — 3 slots, tap to apply, icon to save.
                Row(
                  children: [
                    const Icon(Icons.bookmark_border,
                        size: 15, color: AppTheme.gold),
                    const SizedBox(width: 5),
                    Text(
                      s.armyPresetsTitle,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.gold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in _presets)
                      Container(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                            8, 4, 4, 4),
                        decoration: BoxDecoration(
                          color: const Color(0x88132232),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: preset.isEmpty
                                ? const Color(0x44D9A441)
                                : AppTheme.gold,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: preset.isEmpty
                                  ? null
                                  : () => _applyPreset(preset, s),
                              child: Text(
                                preset.name ??
                                    '${s.armyPresetSlot} ${preset.slot}${preset.isEmpty ? ' (${s.armyPresetEmpty})' : ''}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: preset.isEmpty
                                      ? AppTheme.sand
                                      : AppTheme.ivory,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => _savePreset(preset.slot, s),
                              child: Tooltip(
                                message: s.armyPresetSave,
                                child: const Icon(Icons.save_outlined,
                                    size: 16, color: AppTheme.gold),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                if (_presetNotice != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _presetNotice!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFF3CF7A),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                if (_preview != null)
                  GamePanel.card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.schedule,
                                size: 15, color: AppTheme.gold),
                            const SizedBox(width: 4),
                            Text(
                              '${s.marchTravelTime}: ${s.formatClock(Duration(seconds: _preview!.travelSeconds))}',
                              style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.ivory,
                                  fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        if (purpose == 'gather' || purpose == 'attack_city')
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.inventory_2_outlined,
                                  size: 15, color: Color(0xFF7BD389)),
                              const SizedBox(width: 4),
                              Text(
                                '${s.marchLoad}: ${AppStrings.ltr(formatCount(_preview!.load))} · ${s.rallyMarchCapLabel}: ${AppStrings.ltr(formatCount(widget.city.army.marchCap))}',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppTheme.ivory,
                                    fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.flag_outlined,
                                size: 15, color: AppTheme.sand),
                            const SizedBox(width: 4),
                            Text(
                              '${s.marchSlots}: ${AppStrings.ltr('${_preview!.slotsUsed}/${_preview!.slotsMax}')}',
                              style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.sand,
                                  fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        if (purpose == 'attack_pve' &&
                            _preview!.difficulty != null &&
                            _preview!.yourPower != null &&
                            _preview!.recommendedPower != null)
                          Builder(
                            builder: (_) {
                              final diff = _preview!.difficulty!;
                              final badgeColor = switch (diff) {
                                'easy' => const Color(0xFF56AD5E),
                                'even' => const Color(0xFFE9A825),
                                _ => const Color(0xFFD9534F),
                              };
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: badgeColor),
                                ),
                                child: Text(
                                  '${s.difficultyLabel(diff)} · ${s.marchYourPower} ${AppStrings.ltr(formatCount(_preview!.yourPower!))} / ${s.marchRecommendedPower} ${AppStrings.ltr(formatCount(_preview!.recommendedPower!))}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: badgeColor,
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                for (final t in availableTroops) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.troop(t.type)} T${t.tier}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      TroopCountField(
                        key: ValueKey('march_count_${t.type}:${t.tier}'),
                        value: _selected['${t.type}:${t.tier}'] ?? 0,
                        max: t.count,
                        onChanged: (v) {
                          setState(() {
                            _selected['${t.type}:${t.tier}'] = v;
                            _presetNotice = null;
                          });
                          _schedulePreview();
                        },
                      ),
                    ],
                  ),
                  Slider(
                    value: (_selected['${t.type}:${t.tier}'] ?? 0).toDouble(),
                    min: 0,
                    max: t.count.toDouble(),
                    divisions: t.count > 1 ? t.count : 1,
                    activeColor: AppTheme.gold,
                    onChanged: (v) {
                      setState(() {
                        _selected['${t.type}:${t.tier}'] = v.round();
                        _presetNotice = null;
                      });
                      _schedulePreview();
                    },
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
                          onTap: () {
                            setState(() => _formation = f);
                            _schedulePreview();
                          },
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
                          onTap: () {
                            setState(() => _heroId = null);
                            _schedulePreview();
                          },
                        ),
                        for (final h in recruitedHeroes)
                          GameChip(
                            label: '${s.hero(h.key)} (${s.level} ${h.level})',
                            selected: _heroId == h.id,
                            onTap: () {
                              setState(() => _heroId = h.id);
                              _schedulePreview();
                            },
                          ),
                      ],
                    ),
                  ],
                ],
                SizedBox(height: guided ? 34 : 14),
                BlocListener<CityCubit, CityState>(
                  listenWhen: (a, b) =>
                      b.actionError != null && b.actionError != a.actionError,
                  listener: (context, state) {
                    final err = state.actionError!;
                    setState(() => _sendError =
                        s.error(err.code, network: err.isNetwork));
                    context.read<CityCubit>().clearActionError();
                  },
                  child: _sendError == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            _sendError!,
                            key: const ValueKey('march_send_error'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFFFF9A90),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                ),
                GuideSpotlight(
                  active: guided,
                  circular: false,
                  child: GameButton(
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

class _MapFavoritesSheet extends StatefulWidget {
  const _MapFavoritesSheet({
    required this.currentX,
    required this.currentY,
    required this.onJump,
  });

  final int currentX;
  final int currentY;
  final void Function(int x, int y) onJump;

  @override
  State<_MapFavoritesSheet> createState() => _MapFavoritesSheetState();
}

class _MapFavoritesSheetState extends State<_MapFavoritesSheet> {
  final _labelCtrl = TextEditingController();
  List<MapFavoriteItem> _items = const [];
  bool _loading = true;
  bool _saving = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final items = await context.read<CityCubit>().fetchFavorites();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _saveCurrent(AppStrings s) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _notice = null;
    });
    final res = await context.read<CityCubit>().addFavorite(
          x: widget.currentX,
          y: widget.currentY,
          label: _labelCtrl.text,
        );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (res.items != null) {
        _items = res.items!;
        _labelCtrl.clear();
        _notice = s.mapFavoriteSaved;
      } else {
        _notice = res.errorCode == 'favorites_full'
            ? s.mapFavoriteFull
            : s.error(res.errorCode ?? 'error');
      }
    });
  }

  Future<void> _remove(int id) async {
    final items = await context.read<CityCubit>().deleteFavorite(id);
    if (!mounted || items == null) return;
    setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return SafeArea(
      child: GamePanel(
        margin: const EdgeInsets.fromLTRB(6, 0, 6, 6),
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: GameTitleRibbon(title: s.mapFavorites)),
              const SizedBox(height: 10),
              TextField(
                controller: _labelCtrl,
                maxLength: 40,
                decoration: InputDecoration(
                  hintText: s.mapFavoriteLabelHint,
                  counterText: '',
                ),
              ),
              const SizedBox(height: 8),
              GameButton(
                label:
                    '${s.mapFavoriteSaveHere} (${AppStrings.ltr('${widget.currentX},${widget.currentY}')})',
                icon: Icons.star,
                busy: _saving,
                onTap: _saving ? null : () => _saveCurrent(s),
              ),
              if (_notice != null) ...[
                const SizedBox(height: 8),
                Text(
                  _notice!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFF3CF7A),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (_loading)
                const Center(
                    child: CircularProgressIndicator(color: AppTheme.gold))
              else if (_items.isEmpty)
                Text(
                  s.mapFavoriteEmpty,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.sand),
                )
              else
                for (final fav in _items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => widget.onJump(fav.x, fav.y),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0x66122130),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: const Color(0x44D9A441)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.location_on,
                                      size: 16, color: AppTheme.gold),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      fav.label ??
                                          AppStrings.ltr('${fav.x},${fav.y}'),
                                      style: const TextStyle(
                                        color: AppTheme.ivory,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    AppStrings.ltr('(${fav.x},${fav.y})'),
                                    style: const TextStyle(
                                      color: AppTheme.sand,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              color: Color(0xFFFF9A90), size: 20),
                          onPressed: () => _remove(fav.id),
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
