import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/ui/size_reporter.dart';
import '../../rally/view/incoming_attack_banner.dart';
import '../../rally/view/open_rally_sheet.dart';
import '../../rally/view/war_screen.dart';
import '../../reinforcement/view/send_reinforcement_sheet.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/guide_step.dart';
import 'battle_screen.dart';
import 'block_player.dart';
import 'count_badge.dart';
import 'emir_forge_screen.dart';
import 'guide_spotlight.dart';
import 'last_chat_strip.dart';
import 'mail_screen.dart';
import 'map_curtain.dart';
import 'map_hud.dart';
import 'map_prepare_screen.dart';
import 'map_target.dart';
import 'map_tools.dart';
import 'player_profile_dialog.dart';
import 'shield_dialog.dart';
import 'troop_count_field.dart';
import 'world_map_iso.dart';
import 'world_map_marches.dart';
import 'world_map_view.dart';

export 'world_map_view.dart' show WorldMapViewport;

Future<void> showWorldMapScreen(
  BuildContext context, {
  int? initialX,
  int? initialY,
}) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    MapCurtainRoute<void>(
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

  /// Why the last piece of the map did not arrive.
  ApiException? _loadError;
  Timer? _retryLoad;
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

  final _clock = MarchClock();

  /// Marches of the last answer, to tell what changed. Empty news after a restart.
  List<MarchInfo>? _knownMarches;
  final _news = <String>[];
  Timer? _newsTimer;

  final _kept = <String, (Object, Widget)>{};
  double _topHeight = 0;
  double _bottomHeight = 0;
  double _cardHeight = 0;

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
        child: MapFavoritesSheet(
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

  @override
  void initState() {
    super.initState();
    final city = context.read<CityCubit>().state.city;
    _knownMarches = city?.marches;
    final startX = widget.initialX ?? city?.x ?? 250;
    final startY = widget.initialY ?? city?.y ?? 250;
    _cameraX = startX.toDouble();
    _cameraY = startY.toDouble();
    _fetchChunkAt(startX, startY, force: true, isInitial: true);
  }

  @override
  void dispose() {
    _loadDebounce?.cancel();
    _retryLoad?.cancel();
    _newsTimer?.cancel();
    _clock.dispose();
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

  /// The map's answer is a moment old: my own shield follows the clock instead, so the
  /// dome comes with a new shield and goes when it ends.
  void _followOwnShield(City city, DateTime now) {
    final at = (city.x, city.y);
    final tile = _tiles[at];
    final mine = tile?['city'];
    if (mine is! Map || mine['is_mine'] != true) return;
    final shielded = city.hasShieldAt(now);
    if (mine['shielded'] == shielded) return;
    _tiles[at] = {
      ...tile!,
      'city': {...Map<String, dynamic>.from(mine), 'shielded': shielded},
    };
    _tilesVersion++;
  }

  List<MapSceneItem> _sceneInView() {
    // Tall pictures reach into the screen from tiles just outside it.
    final bounds = WorldMapViewport.tilesCovering(
      _worldRect.inflate(MapSceneItem.citySize * 0.8),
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
        _loadError = null;
      });
      loaded = true;
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e;
          _initialLoading = false;
        });
        // The holes fill up by themselves once the connection is back.
        _retryLoad?.cancel();
        _retryLoad = Timer(const Duration(seconds: 4), _loadVisibleChunks);
      }
    } catch (_) {
      // An answer that cannot be read must not leave the spinner forever.
      if (mounted) setState(() => _initialLoading = false);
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

    return MultiBlocListener(
      listeners: [
        BlocListener<CityCubit, CityState>(
          listenWhen: (a, b) =>
              b.actionError != null && b.actionError != a.actionError,
          listener: (context, state) {
            final err = state.actionError;
            // The march screen covers the snack bar, so it shows the error itself.
            if (err != null && !_preparing) {
              _notice(s.error(err.code, network: err.isNetwork), bad: true);
              context.read<CityCubit>().clearActionError();
            }
          },
        ),
        BlocListener<CityCubit, CityState>(
          listenWhen: (a, b) => a.city?.marches != b.city?.marches,
          listener: (context, state) => _followMarches(state),
        ),
      ],
      child: BlocBuilder<CityCubit, CityState>(
        builder: (context, state) {
          final city = state.city;
          if (city == null) return const SizedBox.shrink();
          final now = state.now ?? DateTime.now().toUtc();

          return PopScope(
            canPop: _selected == null && !_searchOpen,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              setState(() {
                // What was opened last closes first.
                if (_selected != null) {
                  _selected = null;
                } else {
                  _searchOpen = false;
                }
              });
            },
            child: Scaffold(
              backgroundColor: const Color(0xFF0B1424),
              resizeToAvoidBottomInset: false,
              body: LayoutBuilder(
                builder: (context, constraints) {
                  _viewport = constraints.biggest;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: _initialLoading
                            ? const Center(
                                child: CircularProgressIndicator(
                                    color: AppTheme.gold),
                              )
                            : _loadError != null && _loadedChunks.isEmpty
                                ? Padding(
                                    // Between the two rows of side buttons.
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 50),
                                    child: Kit2LoadError(
                                      message: s.error(_loadError!.code,
                                          network: _loadError!.isNetwork),
                                      onRetry: _loadVisibleChunks,
                                    ),
                                  )
                                : _canvas(context, city, now),
                      ),
                      ..._overlay(context, s, state, city, now),
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  void _notice(String text, {bool bad = false}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: bad ? const Color(0xFFB33A2E) : null,
    ));

  /// Tells of armies that arrived or came home since the last answer.
  void _followMarches(CityState state) {
    final after = state.city?.marches;
    if (after == null) return;
    final before = _knownMarches;
    _knownMarches = after;
    if (before == null) return;
    // Another screen on top tells its own story.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final s = AppStrings.of(context);
    for (final (march, news)
        in marchNews(before, after, state.now ?? DateTime.now().toUtc())) {
      final target = _marchTarget(s, march);
      final where = target == null ? '' : ' · $target';
      switch (news) {
        case MarchNews.home:
          _tell(s.get('march_news_home') + where);
        case MarchNews.arrived:
          _tell(s.get('march_news_arrived') + where);
          if (march.battleReportId case final int id) {
            _tellResult(id);
          } else if (march.purpose == 'gather' && march.status == 'returning') {
            _tell(s.get('march_news_gathered'));
          }
      }
    }
  }

  Future<void> _tellResult(int reportId) async {
    final s = AppStrings.of(context);
    try {
      final reports = await context.read<CityCubit>().fetchBattleReports();
      if (!mounted) return;
      final outcome = reports
          .where((r) => (r['id'] as num?)?.toInt() == reportId)
          .firstOrNull?['outcome'];
      if (outcome is String) _tell(s.get('march_news_$outcome'));
    } catch (_) {
      // The report is still in the mail.
    }
  }

  void _tell(String text) {
    setState(() => _news.add(text));
    _newsTimer ??= Timer.periodic(const Duration(milliseconds: 2800), (timer) {
      if (!mounted) return;
      setState(() => _news.removeAt(0));
      if (_news.isEmpty) {
        timer.cancel();
        _newsTimer = null;
      }
    });
  }

  String? _marchTarget(AppStrings s, MarchInfo m) {
    final tile = _tiles[(m.toX, m.toY)];
    return tile == null ? null : mapTargetName(s, tile);
  }

  /// Keeps a part of the screen as it is while the map is dragged under it: Flutter
  /// skips a widget it is handed twice.
  Widget _keep(String slot, Object key, Widget Function() build) {
    final old = _kept[slot];
    if (old != null && old.$1 == key) return old.$2;
    final made = build();
    _kept[slot] = (key, made);
    return made;
  }

  Widget _searchPanel(BuildContext context, AppStrings s) {
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xF20E1A2C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xAAD9A441)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              MapChoice(
                label: s.mapSearchEnemy,
                selected: _searchType == 'enemy',
                onTap: () => setState(() {
                  _searchType = 'enemy';
                  _searchResults = const [];
                  _searchNotice = null;
                }),
              ),
              MapChoice(
                label: s.mapSearchResource,
                selected: _searchType == 'resource',
                onTap: () => setState(() {
                  _searchType = 'resource';
                  _searchResults = const [];
                  _searchNotice = null;
                }),
              ),
              MapChoice(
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
                MapChoice(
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
                  MapChoice(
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

  /// Everything over the map.
  List<Widget> _overlay(BuildContext context, AppStrings s, CityState state,
      City city, DateTime now) {
    final chosen = _selected == null ? null : _tiles[_selected];
    final language = s.locale.languageCode;
    final region = _regionForCamera();
    final displayX = _cameraX.round().clamp(0, _mapSize - 1);
    final displayY = _cameraY.round().clamp(0, _mapSize - 1);

    final home = chosen != null || _searchOpen || _initialLoading
        ? null
        : MapHomeArrow.place(
            _screenOf(city.x, city.y),
            // Half a city past the edge still shows it.
            Rect.fromLTRB(0, _topHeight, _viewport.width,
                    _viewport.height - _bottomHeight)
                .inflate(MapSceneItem.citySize / 4),
            Rect.fromLTRB(
              62 + MapHomeArrow.size.width / 2,
              _topHeight + MapHomeArrow.size.height / 2 + 4,
              _viewport.width - 62 - MapHomeArrow.size.width / 2,
              _viewport.height -
                  _bottomHeight -
                  MapHomeArrow.size.height / 2 -
                  4,
            ),
          );

    return [
      if (home != null)
        Positioned(
          key: const Key('map_home_arrow'),
          left: home.at.dx - MapHomeArrow.size.width / 2,
          top: home.at.dy - MapHomeArrow.size.height / 2,
          width: MapHomeArrow.size.width,
          height: MapHomeArrow.size.height,
          child: MapHomeArrow(
            angle: home.angle,
            distance: mapDistance(city, displayX, displayY),
            palaceLevel: city.palaceLevel,
            onTap: () => _jumpTo(city.x, city.y, resetZoom: true),
          ),
        ),
      Positioned.fill(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HeightReporter(
              onHeight: (h) => _measured(() => _topHeight = h),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _keep(
                    'top',
                    (state, language),
                    () => DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xE6080E18), Color(0x99080E18)],
                        ),
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: MapTopBar(
                          state: state,
                          onAvatar: () => showEmirForgeScreen(context),
                        ),
                      ),
                    ),
                  ),
                  if (chosen == null) ...[
                    IncomingAttackBanner(
                      city: city,
                      now: now,
                    ),
                    if (_searchOpen)
                      _searchPanel(context, s)
                    else if (city.marches.isNotEmpty)
                      ConstrainedBox(
                        constraints:
                            BoxConstraints(maxHeight: _viewport.height * .42),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(8, 5, 8, 0),
                          child: _keep(
                            'marches',
                            (city.marches, now, _tilesVersion, language),
                            () => MapMarchRows(
                              marches: city.marches,
                              now: now,
                              targetName: (m) => _marchTarget(s, m),
                            ),
                          ),
                        ),
                      ),
                    if (_news.isNotEmpty) _newsStrip(_news.first),
                  ],
                ],
              ),
            ),
            Expanded(
              child: chosen != null
                  ? const SizedBox.shrink()
                  : _keep(
                      'sides',
                      (
                        city.alliance?.id,
                        city.badges['mail_unread'],
                        city.hasShieldAt(now),
                        _searchOpen,
                        language,
                      ),
                      () => _sideButtons(context, s, now),
                    ),
            ),
            if (chosen == null)
              HeightReporter(
                onHeight: (h) => _measured(() => _bottomHeight = h),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _bottomBar(context, s, region, displayX, displayY),
                      _keep('chat', (city.alliance, language),
                          () => LastChatStrip(alliance: city.alliance)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      if (chosen != null) ..._targetPanel(context, city, now, chosen),
    ];
  }

  void _measured(VoidCallback set) {
    if (mounted) setState(set);
  }

  /// Passes over the map and is gone; it takes no taps.
  Widget _newsStrip(String text) => IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Center(
            child: Container(
              key: const Key('march_news'),
              margin: const EdgeInsets.symmetric(horizontal: 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xF01B2B47),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Kit2Colors.title),
              ),
              child: Semantics(
                liveRegion: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    text,
                    style: const TextStyle(
                      color: Kit2Colors.title,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _sideButtons(BuildContext context, AppStrings s, DateTime now) {
    final city = context.read<CityCubit>().state.city!;
    Widget column(AlignmentDirectional side, List<Widget> buttons) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: side,
          child: Column(
            children: [
              for (final b in buttons)
                Padding(padding: const EdgeInsets.only(top: 6), child: b),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          column(AlignmentDirectional.topStart, [
            _side(
              s.shield,
              picture: GameArt.war('defense'),
              lit: city.hasShieldAt(now),
              onTap: () {
                final state = context.read<CityCubit>().state;
                _showShieldDialog(
                    context, state.city!, state.now ?? DateTime.now().toUtc());
              },
            ),
            CountBadge(
              count: city.badges['mail_unread'] ?? 0,
              child: _side(
                s.mailTitle,
                picture: GameArt.menu('mail'),
                onTap: () => showMailScreen(context),
              ),
            ),
            _side(
              s.get('map_reports'),
              picture: GameArt.menu('quests'),
              onTap: () => showBattleScreen(context, reports: true),
            ),
          ]),
          column(AlignmentDirectional.topEnd, [
            _side(
              s.get('map_search_short'),
              picture: GameArt.menu('search'),
              lit: _searchOpen,
              onTap: () => setState(() => _searchOpen = !_searchOpen),
            ),
            _side(
              s.mapFavorites,
              icon: Icons.star,
              onTap: () => _openFavoritesSheet(context),
            ),
            CountBadge(
              key: const ValueKey('map_war_badge'),
              count: city.badges['alliance_incoming_attacks'] ?? 0,
              child: _side(
                s.get('map_rallies'),
                picture: GameArt.war('rally'),
                onTap: () =>
                    context.read<CityCubit>().state.city?.alliance == null
                        ? _notice(s.warNoAllianceMessage)
                        : showWarScreen(context),
              ),
            ),
            _side(
              s.get('map_skills'),
              picture: GameArt.emirSkill('al_nafir'),
              onTap: () =>
                  showEmirForgeScreen(context, initialTab: EmirForgeTab.skills),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _side(
    String label, {
    String? picture,
    IconData icon = Icons.circle_outlined,
    bool lit = false,
    required VoidCallback onTap,
  }) =>
      SizedBox(
        width: 58,
        child: MapRoundButton(
          label: label,
          picture: picture,
          fallback: icon,
          lit: lit,
          onTap: onTap,
        ),
      );

  Widget _bottomBar(
          BuildContext context, AppStrings s, String region, int x, int y) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(5, 0, 5, 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _side(
              s.get('map_to_city'),
              picture: GameArt.menu('city'),
              onTap: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: Center(
                child: Semantics(
                  button: true,
                  label: '${s.mapJumpCoords} ${AppStrings.coords(x, y)}',
                  excludeSemantics: true,
                  child: GestureDetector(
                    key: const Key('map_coords'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _showJumpDialog(context),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 40),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xE60B1424),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xAAD9A441)),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _fetching
                                ? const SizedBox.square(
                                    dimension: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: AppTheme.gold),
                                  )
                                : Icon(
                                    _loadError == null
                                        ? Icons.my_location
                                        : Icons.cloud_off_rounded,
                                    size: 15,
                                    color: Kit2Colors.title),
                            const SizedBox(width: 7),
                            Text(
                              _loadError == null
                                  ? '${s.regionName(region)} '
                                      '${AppStrings.coords(x, y)}'
                                  : s.error(_loadError!.code,
                                      network: _loadError!.isNetwork),
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Keeps the coordinates in the middle.
            const SizedBox(width: 58),
          ],
        ),
      );

  Widget _canvas(BuildContext context, City city, DateTime now) {
    final s = AppStrings.of(context);
    _followOwnShield(city, now);
    final scene = _sceneInView();
    final prey = GuideStep.waitsAt(city, 'map') ? _nearestBandits(city) : null;
    final still = GameAudio.instance.reducedMotion;
    _clock.sync(now, running: !still && _marchInView(city.marches));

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
                  clock: _clock,
                  reducedMotion: still,
                  describe: (item) => mapTargetName(s, item.tile!),
                  onSelect: (item) =>
                      setState(() => _selected = (item.x, item.y)),
                ),
              ),
            ),
          ),
        ),
        if (prey != null && prey != _selected) _guideArrowTo(prey),
      ],
    );
  }

  /// Whether a walking army or its road may be on screen.
  bool _marchInView(List<MarchInfo> marches) {
    final world = _worldRect.inflate(marchSpriteSize);
    return marches.any((m) =>
        marchMoves(m) &&
        Rect.fromPoints(
          WorldMapIso.gridToIso(m.fromX.toDouble(), m.fromY.toDouble()),
          WorldMapIso.gridToIso(m.toX.toDouble(), m.toY.toDouble()),
        ).overlaps(world));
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
      above.dy.clamp(_topHeight + half + 6,
          math.max(_topHeight + half + 6, _viewport.height - 90)),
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

  /// Buttons around a chosen city, or the card of a camp or a field.
  List<Widget> _targetPanel(
    BuildContext context,
    City city,
    DateTime now,
    Map<String, dynamic> tile,
  ) {
    final actions = _actionsFor(context, city, now, tile);
    final item = MapSceneItem.forTile(tile);
    final at = (item.x, item.y);

    if (item.kind != MapItemKind.city) {
      return [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: MapTargetCard(
              key: ValueKey(at),
              city: city,
              tile: tile,
              action: actions.first,
              energyCost: switch (tile['type']) {
                'enemy' => city.rules.pveEnergyCost,
                'big_raider_camp' => city.rules.rallyCampEnergyCost,
                _ => null,
              },
              guided: tile['type'] == 'enemy' &&
                  GuideStep.waitsAt(city, 'map') &&
                  _nearestBandits(city) == at,
            ),
          ),
        ),
      ];
    }

    return [
      Positioned.fill(
        child: MapActionRing(
          centre: _screenOf(item.x, item.y) -
              Offset(0, item.rect.height * _scale * .28),
          area: Rect.fromLTRB(4, _topHeight + 4, _viewport.width - 4,
              _viewport.height - _cardHeight - 4),
          actions: actions,
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: HeightReporter(
          onHeight: (h) => _measured(() => _cardHeight = h),
          child: SafeArea(
            top: false,
            child: MapCityCard(city: city, tile: tile),
          ),
        ),
      ),
    ];
  }

  List<MapAction> _actionsFor(
    BuildContext context,
    City city,
    DateTime now,
    Map<String, dynamic> tile,
  ) {
    final s = AppStrings.of(context);
    final info = tile['city'] as Map?;
    final name = mapTargetName(s, tile);
    void march() => _openPrepare(context, city, tile);

    MapAction act(
            String? icon, IconData fallback, String label, VoidCallback onTap,
            {bool blocked = false}) =>
        (
          icon: icon,
          fallback: fallback,
          label: label,
          blocked: blocked,
          onTap: onTap,
        );

    Future<void> openRally(String targetType) async {
      final rally = await showOpenRallySheet(
        context,
        targetType: targetType,
        toX: (tile['x'] as num).toInt(),
        toY: (tile['y'] as num).toInt(),
        targetTitle: name,
        targetLevel: (tile['level'] as num?)?.toInt(),
      );
      // The target's card makes room for the rally in the list of marches.
      if (rally != null && mounted) setState(() => _selected = null);
    }

    final rally = GameArt.war('rally');
    final attack = GameArt.war('attack');
    switch (tile['type']) {
      case 'resource':
        return [
          act(GameArt.war('gather'), Icons.shopping_basket, s.get('map_gather'),
              march),
        ];
      case 'enemy':
        return [act(attack, Icons.gavel, s.get('map_attack'), march)];
      case 'big_raider_camp':
        final alone = city.alliance == null;
        return [
          act(
            rally,
            Icons.campaign,
            s.mapActionRally,
            alone
                ? () => _notice(s.warNoAllianceMessage)
                : () => openRally('big_raider_camp'),
            blocked: alone,
          ),
        ];
    }

    if (info?['is_mine'] == true) {
      return [
        act(GameArt.menu('city'), Icons.home, s.get('map_enter'),
            () => Navigator.of(context).pop()),
        act(GameArt.war('defense'), Icons.shield, s.shield,
            () => _showShieldDialog(context, city, now)),
      ];
    }

    final cityId = (info?['id'] as num?)?.toInt();
    final ally = info?['is_ally'] == true;
    final palace = (info?['palace_level'] as num?)?.toInt() ?? 1;
    final tooLow =
        !ally && city.palaceLevel - palace >= city.rules.pvpMaxPalaceGap;
    void tooLowNotice() => _notice(s.error('target_palace_too_low'), bad: true);

    return [
      if (cityId != null)
        act(
          null,
          Icons.person,
          s.get('player_profile'),
          () => showPlayerProfile(context, cityId: cityId, cityName: name),
        ),
      if (!ally && city.alliance != null)
        act(rally, Icons.campaign, s.mapActionRally,
            tooLow ? tooLowNotice : () => openRally('city'),
            blocked: tooLow),
      if (!ally)
        act(attack, Icons.gavel, s.get('map_attack'),
            tooLow ? tooLowNotice : march,
            blocked: tooLow),
      if (ally && cityId != null)
        act(
          GameArt.war('defense'),
          Icons.shield_outlined,
          s.reinforceTitle,
          () => showSendReinforcementSheet(
            context,
            targetCityId: cityId,
            targetCityName: name,
          ),
        ),
      act(null, Icons.visibility, s.scout, () => _scout(context, tile)),
      if (cityId != null)
        act(
          null,
          Icons.block,
          s.blockPlayer,
          () => blockPlayerFlow(context, cityId: cityId, cityName: name),
        ),
    ];
  }

  Future<void> _scout(BuildContext context, Map<String, dynamic> tile) async {
    final s = AppStrings.of(context);
    if (!await confirmShieldLoss(context, confirmLabel: s.scout)) return;
    if (!context.mounted) return;
    final report =
        await context.read<CityCubit>().scoutTile((tile['id'] as num).toInt());
    if (!context.mounted || report == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => Kit2Dialog(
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
            Text(
                '${s.power}: ${formatCount((report['power'] as num?)?.toInt() ?? 0)}'),
            Text(
                '${s.totalTroops}: ${formatCount((report['total_troops'] as num?)?.toInt() ?? 0)}'),
          ],
        ),
      ),
    );
  }

  void _showJumpDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => CoordJumpDialog(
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

  /// The march screen is on top and shows the server's refusals itself.
  bool _preparing = false;

  void _openPrepare(
      BuildContext context, City city, Map<String, dynamic> tile) {
    final cubit = context.read<CityCubit>();
    _preparing = true;
    Navigator.of(context)
        .push(gamePageRoute<void>(
          builder: (_) => BlocProvider.value(
            value: cubit,
            child: MapPrepareScreen(
              city: city,
              tile: tile,
              onDispatched: () {
                setState(() => _selected = null);
                _fetchChunkAt(_cameraX.round(), _cameraY.round(), force: true);
              },
            ),
          ),
        ))
        .whenComplete(() => _preparing = false);
  }
}
