import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import 'battle_screen.dart';

Future<void> showWorldMapScreen(BuildContext context) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const WorldMapScreen(),
      ),
    ),
  );
}

class WorldMapScreen extends StatefulWidget {
  const WorldMapScreen({super.key});

  @override
  State<WorldMapScreen> createState() => _WorldMapScreenState();
}

class _WorldMapScreenState extends State<WorldMapScreen> {
  Map<String, dynamic>? _chunk;
  bool _loading = true;
  int _centerX = 250;
  int _centerY = 250;

  @override
  void initState() {
    super.initState();
    final city = context.read<CityCubit>().state.city;
    if (city != null) {
      _centerX = city.x;
      _centerY = city.y;
    }
    _loadChunk(_centerX, _centerY);
  }

  Future<void> _loadChunk(int x, int y) async {
    setState(() => _loading = true);
    try {
      final chunk =
          await context.read<CityCubit>().fetchMapChunk(x: x, y: y);
      if (!mounted) return;
      setState(() {
        _chunk = chunk;
        _centerX = (chunk['center_x'] as num?)?.toInt() ?? x;
        _centerY = (chunk['center_y'] as num?)?.toInt() ?? y;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  void _pan(int dx, int dy) => _loadChunk(_centerX + dx, _centerY + dy);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocConsumer<CityCubit, CityState>(
      listenWhen: (a, b) => b.actionError != null && b.actionError != a.actionError,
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
        final region = (_chunk?['region'] as String?) ?? 'plains';
        final radius = (_chunk?['radius'] as num?)?.toInt() ?? 6;
        final tiles = ((_chunk?['tiles'] as List?) ?? const [])
            .map((e) => e as Map<String, dynamic>)
            .toList();

        final tileByCoord = <String, Map<String, dynamic>>{};
        for (final t in tiles) {
          tileByCoord['${t['x']},${t['y']}'] = t;
        }

        final shielded = city.hasShieldAt(now);

        return GameScreenScaffold(
          bgKey: 'world_map',
          scrimOpacity: 0.28,
          useSafeArea: false,
          appBar: AppBar(
            backgroundColor: AppTheme.panel,
            foregroundColor: AppTheme.ivory,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.regionName(region),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.gold,
                  ),
                ),
                Text(
                  'X $_centerX · Y $_centerY',
                  style: const TextStyle(fontSize: 11, color: AppTheme.sand),
                ),
              ],
            ),
            actions: [
              // Energy pill
              Container(
                margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B3447),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF5FA8D3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.bolt, size: 15, color: Color(0xFF7FD1FF)),
                    const SizedBox(width: 2),
                    Text(
                      '${city.emir.energy}/${city.emir.maxEnergy}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ivory,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: s.shield,
                icon: Icon(
                  shielded ? Icons.shield : Icons.shield_outlined,
                  color: shielded ? const Color(0xFF5CE1E6) : AppTheme.sand,
                ),
                onPressed: () => _showShieldDialog(context, city, now),
              ),
              IconButton(
                tooltip: s.battleReports,
                icon: const Icon(Icons.military_tech, color: AppTheme.gold),
                onPressed: () => showBattleScreen(context),
              ),
            ],
          ),
          body: Column(
            children: [
              if (city.marches.isNotEmpty)
                _ActiveMarchesBar(marches: city.marches, now: now),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(color: AppTheme.gold),
                      )
                    : Stack(
                        children: [
                          InteractiveViewer(
                            minScale: 0.6,
                            maxScale: 2.2,
                            constrained: false,
                            boundaryMargin: const EdgeInsets.all(80),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Opacity(
                                        opacity: 0.28,
                                        child: GameAssetImage(
                                          assetPath:
                                              GameAssetImage.mapRegion(region),
                                          fit: BoxFit.cover,
                                          fallback: const SizedBox.shrink(),
                                        ),
                                      ),
                                    ),
                                  ),
                                  _MapGrid(
                                    centerX: _centerX,
                                    centerY: _centerY,
                                    radius: radius,
                                    tileByCoord: tileByCoord,
                                    onTapTile: (tile) =>
                                        _openTileSheet(context, city, tile),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Pan controls & return to city
                          PositionedDirectional(
                            bottom: 14,
                            start: 14,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.gold,
                                foregroundColor: const Color(0xFF1A140B),
                              ),
                              onPressed: () => _loadChunk(city.x, city.y),
                              icon: const Icon(Icons.home, size: 18),
                              label: Text(
                                '${s.backToCity} (${city.x},${city.y})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          PositionedDirectional(
                            bottom: 14,
                            end: 14,
                            child: _PanPad(
                              onNorth: () => _pan(0, -6),
                              onSouth: () => _pan(0, 6),
                              onWest: () => _pan(-6, 0),
                              onEast: () => _pan(6, 0),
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

  void _showShieldDialog(BuildContext context, City city, DateTime now) {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final shielded = city.hasShieldAt(now);

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppTheme.panel,
        title: Text(s.shield, style: const TextStyle(color: AppTheme.gold)),
        content: Column(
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
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.ivory,
                    side: const BorderSide(color: AppTheme.gold),
                  ),
                  icon: const Icon(Icons.shield, size: 18, color: AppTheme.gold),
                  label: Text('${s.shieldTier(tier.$1)} · ${tier.$2} ${s.gold}'),
                  onPressed: () {
                    Navigator.of(dialogCtx).pop();
                    cubit.activateShield(tier.$1).then((_) {
                      if (mounted) _loadChunk(_centerX, _centerY);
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
      backgroundColor: AppTheme.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _TileActionSheet(
          city: city,
          tile: tile,
          onDispatched: () => _loadChunk(_centerX, _centerY),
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

class _MapGrid extends StatelessWidget {
  const _MapGrid({
    required this.centerX,
    required this.centerY,
    required this.radius,
    required this.tileByCoord,
    required this.onTapTile,
  });

  final int centerX;
  final int centerY;
  final int radius;
  final Map<String, Map<String, dynamic>> tileByCoord;
  final void Function(Map<String, dynamic> tile) onTapTile;

  @override
  Widget build(BuildContext context) {
    final dim = radius * 2 + 1;
    const cellSize = 62.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(dim, (row) {
        final y = centerY - radius + row;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(dim, (col) {
            final x = centerX - radius + col;
            final tile = tileByCoord['$x,$y'];
            return SizedBox(
              width: cellSize,
              height: cellSize,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: _TileCell(
                  x: x,
                  y: y,
                  tile: tile,
                  onTap: tile == null ? null : () => onTapTile(tile),
                ),
              ),
            );
          }),
        );
      }),
    );
  }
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
              ? const Color(0xFF223624)
              : const Color(0xFF1E3120),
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
        _ => Icons.monetization_on,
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
      final enemySet = data['set_key'] as String?;
      tileAsset = enemySet != null && enemySet.isNotEmpty
          ? GameAssetImage.mapEnemy(enemySet)
          : GameAssetImage.mapTile('bandit_camp');
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border, width: 1.4),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (tileAsset != null)
                  GameAssetImage(
                    assetPath: tileAsset,
                    width: 28,
                    height: 28,
                    fallback: Icon(icon, size: 22, color: iconColor),
                  )
                else
                  Icon(icon, size: 22, color: iconColor),
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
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
              ],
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

class _PanPad extends StatelessWidget {
  const _PanPad({
    required this.onNorth,
    required this.onSouth,
    required this.onWest,
    required this.onEast,
  });

  final VoidCallback onNorth;
  final VoidCallback onSouth;
  final VoidCallback onWest;
  final VoidCallback onEast;

  Widget _btn(IconData icon, VoidCallback onTap) => SizedBox(
        width: 34,
        height: 34,
        child: IconButton(
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            backgroundColor: const Color(0xD9101923),
            foregroundColor: AppTheme.gold,
          ),
          icon: Icon(icon, size: 20),
          onPressed: onTap,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _btn(Icons.keyboard_arrow_up, onNorth),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _btn(Icons.keyboard_arrow_left, onWest),
            const SizedBox(width: 28),
            _btn(Icons.keyboard_arrow_right, onEast),
          ],
        ),
        _btn(Icons.keyboard_arrow_down, onSouth),
      ],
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
      subtitle =
          'X $x · Y $y · ${s.power}: ${targetCity?['power'] ?? 0}';
    }

    final availableTroops =
        widget.city.troops.where((t) => t.count > 0).toList();
    final recruitedHeroes =
        widget.city.heroes.roster.where((h) => h.recruited && h.id != null).toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.gold,
                ),
              ),
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(color: AppTheme.sand)),
              const SizedBox(height: 12),
              if (type == 'city') ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF7FD1FF),
                    side: const BorderSide(color: Color(0xFF5FA8D3)),
                  ),
                  icon: const Icon(Icons.visibility),
                  label: Text(s.scout),
                  onPressed: () async {
                    final cubit = context.read<CityCubit>();
                    final report =
                        await cubit.scoutTile((tile['id'] as num).toInt());
                    if (!context.mounted || report == null) return;
                    Navigator.of(context).pop();
                    showDialog<void>(
                      context: context,
                      builder: (_) => AlertDialog(
                        backgroundColor: AppTheme.panel,
                        title: Text(
                          '${s.scoutReport}: ${report['city_name']}',
                          style: const TextStyle(color: AppTheme.gold),
                        ),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${s.palaceLevel}: ${report['palace_level']}'),
                            Text('${s.power}: ${report['power']}'),
                            Text('${s.totalTroops}: ${report['total_troops']}'),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
              ],
              if (availableTroops.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    s.noTroopsYet,
                    style: const TextStyle(color: AppTheme.sand),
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
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0E1A28),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: barColor.withValues(alpha: 0.7),
                          ),
                        ),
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
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: ratio.clamp(0.0, 1.0),
                                minHeight: 7,
                                backgroundColor: const Color(0xFF1A293A),
                                color: barColor,
                              ),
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
                        ChoiceChip(
                          label: Text(s.formationName(f)),
                          selected: _formation == f,
                          onSelected: (_) => setState(() => _formation = f),
                        ),
                    ],
                  ),
                  if (recruitedHeroes.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int?>(
                      initialValue: _heroId,
                      dropdownColor: AppTheme.panel,
                      decoration: InputDecoration(
                        labelText: s.heroesTab,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem<int?>(
                          value: null,
                          child: Text(s.noHeroSelected),
                        ),
                        for (final h in recruitedHeroes)
                          DropdownMenuItem<int?>(
                            value: h.id,
                            child: Text('${s.hero(h.key)} (Lv ${h.level})'),
                          ),
                      ],
                      onChanged: (v) => setState(() => _heroId = v),
                    ),
                  ],
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.gold,
                    foregroundColor: const Color(0xFF1A140B),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.send),
                  label: Text(
                    '${s.dispatchMarch} · ${s.marchPurpose(purpose)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  onPressed: () async {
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
