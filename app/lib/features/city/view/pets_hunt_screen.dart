import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';

enum PetsHuntTab { hunt, pets, shop }

Future<void> showPetsHuntScreen(
  BuildContext context, {
  PetsHuntTab initialTab = PetsHuntTab.hunt,
}) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: PetsHuntScreen(initialTab: initialTab),
      ),
    ),
  );
}

class PetsHuntScreen extends StatefulWidget {
  const PetsHuntScreen({super.key, this.initialTab = PetsHuntTab.hunt});

  final PetsHuntTab initialTab;

  @override
  State<PetsHuntScreen> createState() => _PetsHuntScreenState();
}

class _PetsHuntScreenState extends State<PetsHuntScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  // Active hunt wave state (pure Flutter animation driven by server target schedule).
  int? _runId;
  List<Map<String, dynamic>> _targets = const [];
  final List<Map<String, int>> _shots = [];
  final Set<int> _hitTargetIndexes = {};
  Stopwatch? _stopwatch;
  Timer? _frameTimer;
  int _elapsedMs = 0;
  int _waveEndMs = 0;
  String? _lastFeedback;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _frameTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await context.read<CityCubit>().fetchPets();
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _startWave() async {
    final wave = await context.read<CityCubit>().startHunt();
    if (!mounted || wave == null) return;

    final rawTargets = (wave['targets'] as List? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (rawTargets.isEmpty) return;

    final last = rawTargets.last;
    final endMs =
        ((last['appear_ms'] as num).toInt()) + ((last['duration_ms'] as num).toInt()) + 600;

    _frameTimer?.cancel();
    _shots.clear();
    _hitTargetIndexes.clear();
    final sw = Stopwatch()..start();

    setState(() {
      _runId = (wave['run_id'] as num).toInt();
      _targets = rawTargets;
      _stopwatch = sw;
      _elapsedMs = 0;
      _waveEndMs = endMs;
      _lastFeedback = null;
      _finishing = false;
    });

    _frameTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      if (!mounted || _stopwatch == null) return;
      final ms = _stopwatch!.elapsedMilliseconds;
      setState(() => _elapsedMs = ms);
      if (ms >= _waveEndMs && !_finishing) {
        _finishWave();
      }
    });
  }

  void _onTapTarget(Map<String, dynamic> target) {
    if (_stopwatch == null || _finishing) return;
    final idx = (target['index'] as num).toInt();
    if (_hitTargetIndexes.contains(idx)) return;

    final tapMs = _stopwatch!.elapsedMilliseconds;
    _hitTargetIndexes.add(idx);
    _shots.add({'target_index': idx, 'tap_ms': tapMs});

    final start = (target['appear_ms'] as num).toInt();
    final dur = (target['duration_ms'] as num).toInt();
    final center = start + dur / 2.0;
    final distRatio = (tapMs - center).abs() / (dur / 2.0);
    final s = AppStrings.of(context);

    setState(() {
      _lastFeedback = distRatio <= 0.30 ? s.bullseyeLabel : s.hitLabel;
    });

    if (_shots.length >= _targets.length && !_finishing) {
      _finishWave();
    }
  }

  Future<void> _finishWave() async {
    if (_finishing || _runId == null) return;
    _finishing = true;
    _frameTimer?.cancel();
    _stopwatch?.stop();

    final runId = _runId!;
    // Ensure at least 1 shot is submitted if the player missed every target.
    final payloadShots = _shots.isNotEmpty
        ? List<Map<String, int>>.from(_shots)
        : [
            {'target_index': 0, 'tap_ms': 0}
          ];

    final res = await context.read<CityCubit>().finishHunt(runId, payloadShots);
    if (!mounted) return;

    setState(() {
      _runId = null;
      _targets = const [];
      _stopwatch = null;
      _finishing = false;
      if (res != null) {
        _data = res.petsDetail;
      }
    });

    if (res != null) {
      _showHuntResultDialog(res.huntResult);
    }
  }

  void _showHuntResultDialog(Map<String, dynamic> result) {
    final s = AppStrings.of(context);
    final rewards = (result['rewards'] as Map<String, dynamic>?) ?? const {};
    final food = (rewards['pet_food'] as num?)?.toInt() ?? 0;
    final tokens = (rewards['hunt_tokens'] as num?)?.toInt() ?? 0;

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.panel,
        title: Text(
          s.huntSummary,
          style: const TextStyle(color: AppTheme.gold, fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _statRow(s.pointsLabel((result['points'] as num?)?.toInt() ?? 0),
                '${s.hitLabel}: ${result['hits'] ?? 0} · ${s.bullseyeLabel}: ${result['bullseyes'] ?? 0}'),
            const SizedBox(height: 8),
            _statRow(s.petFoodLabel, '+$food'),
            const SizedBox(height: 4),
            _statRow(s.huntTokensLabel, '+$tokens'),
            if (rewards['pet_shard'] != null) ...[
              const SizedBox(height: 4),
              _statRow(
                s.petName((rewards['pet_shard']['key'] as String?) ?? ''),
                '+${rewards['pet_shard']['qty'] ?? 1}',
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(MaterialLocalizations.of(ctx).okButtonLabel),
          ),
        ],
      ),
    );
  }

  Widget _statRow(String label, String value) => Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: AppTheme.sand)),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFFF3CF7A),
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocListener<CityCubit, CityState>(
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
      child: DefaultTabController(
        length: 3,
        initialIndex: widget.initialTab.index,
        child: GameScreenScaffold(
          bgKey: 'pets_hunt',
          scrimOpacity: 0.32,
          useSafeArea: false,
          appBar: AppBar(
            backgroundColor: AppTheme.panel,
            foregroundColor: AppTheme.ivory,
            title: Text(
              s.petsHuntTitle,
              style: const TextStyle(
                color: AppTheme.gold,
                fontWeight: FontWeight.w800,
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _runId == null ? _load : null,
              ),
            ],
            bottom: TabBar(
              indicatorColor: AppTheme.gold,
              labelColor: AppTheme.gold,
              unselectedLabelColor: AppTheme.sand,
              tabs: [
                Tab(text: s.tabHunt),
                Tab(text: s.tabPets),
                Tab(text: s.tabHuntShop),
              ],
            ),
          ),
          body: _loading || _data == null
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.gold),
                )
              : TabBarView(
                  children: [
                    _buildHuntTab(context, _data!),
                    _buildPetsTab(context, _data!),
                    _buildShopTab(context, _data!),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildHuntTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final wallet = (data['wallet'] as Map<String, dynamic>?) ?? const {};
    final hunt = (data['hunt'] as Map<String, dynamic>?) ?? const {};
    final unlocked = (data['unlocked'] as bool?) ?? false;
    final arrowsRemaining = (hunt['arrows_remaining'] as num?)?.toInt() ?? 0;
    final dailyArrows = (hunt['daily_arrows'] as num?)?.toInt() ?? 20;
    final weeklyPts = (wallet['weekly_hunt_points'] as num?)?.toInt() ?? 0;

    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _walletBanner(s, wallet, arrowsRemaining, dailyArrows),
          const SizedBox(height: 12),
          if (!unlocked)
            _card(
              child: Text(
                s.error('mews_required'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.sand, fontSize: 14),
              ),
            )
          else if (_runId != null)
            _buildActiveHuntField(s)
          else
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.emoji_events, color: AppTheme.gold, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.weeklyHuntPoints,
                          style: const TextStyle(color: AppTheme.sand),
                        ),
                      ),
                      Text(
                        s.pointsLabel(weeklyPts),
                        style: const TextStyle(
                          color: Color(0xFFF3CF7A),
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: arrowsRemaining > 0 ? _startWave : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E8B6E),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsetsDirectional.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.gps_fixed),
                    label: Text(
                      '${s.startHunt} ($arrowsRemaining/$dailyArrows)',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActiveHuntField(AppStrings s) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _lastFeedback ?? s.tapToShoot,
                  style: const TextStyle(
                    color: Color(0xFFF3CF7A),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${_shots.length} / ${_targets.length}',
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 240,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final laneHeight = constraints.maxHeight / 3;
                final activeWidgets = <Widget>[];

                for (final t in _targets) {
                  final idx = (t['index'] as num).toInt();
                  if (_hitTargetIndexes.contains(idx)) continue;
                  final start = (t['appear_ms'] as num).toInt();
                  final dur = (t['duration_ms'] as num).toInt();
                  if (_elapsedMs < start || _elapsedMs > start + dur) continue;

                  final progress = ((_elapsedMs - start) / dur).clamp(0.0, 1.0);
                  final lane = (t['lane'] as num).toInt().clamp(0, 2);
                  final rare = (t['rare'] as bool?) ?? false;
                  final animal = (t['animal'] as String?) ?? 'hare';

                  activeWidgets.add(
                    Positioned(
                      left: progress * (w - 86),
                      top: lane * laneHeight + 12,
                      child: GestureDetector(
                        onTap: () => _onTapTarget(t),
                        child: Container(
                          width: 82,
                          height: 54,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: rare
                                ? const Color(0xFF9C6B18)
                                : const Color(0xFF244234),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: rare ? const Color(0xFFFFE082) : AppTheme.gold,
                              width: 1.5,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              GameAssetImage(
                                assetPath: GameAssetImage.hunt(animal),
                                width: 32,
                                height: 28,
                                fallback: Icon(
                                  rare ? Icons.auto_awesome : Icons.pets,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                              Text(
                                s.animalName(animal),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }

                return ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF19324A), Color(0xFF2D4C2B)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x88D9A441)),
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: GameAssetImage(
                            assetPath: GameAssetImage.hunt('hunt_valley_bg'),
                            fit: BoxFit.cover,
                            fallback: const SizedBox.shrink(),
                          ),
                        ),
                        ...activeWidgets,
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPetsTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final wallet = (data['wallet'] as Map<String, dynamic>?) ?? const {};
    final hunt = (data['hunt'] as Map<String, dynamic>?) ?? const {};
    final pets = (data['pets'] as List? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final petFood = (wallet['pet_food'] as num?)?.toInt() ?? 0;

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: [
        _walletBanner(
          s,
          wallet,
          (hunt['arrows_remaining'] as num?)?.toInt() ?? 0,
          (hunt['daily_arrows'] as num?)?.toInt() ?? 20,
        ),
        const SizedBox(height: 12),
        for (final pet in pets) ...[
          _buildPetCard(context, s, pet, petFood),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildPetCard(
    BuildContext context,
    AppStrings s,
    Map<String, dynamic> pet,
    int petFood,
  ) {
    final key = (pet['key'] as String?) ?? '';
    final unlocked = (pet['unlocked'] as bool?) ?? false;
    final active = (pet['active'] as bool?) ?? false;
    final level = (pet['level'] as num?)?.toInt() ?? 1;
    final maxLevel = (pet['max_level'] as num?)?.toInt() ?? 60;
    final shards = (pet['shards'] as num?)?.toInt() ?? 0;
    final recruitShards = (pet['recruit_shards'] as num?)?.toInt() ?? 10;
    final nextFood = (pet['next_food_cost'] as num?)?.toInt();
    final statKey = (pet['stat'] as String?) ?? '';
    final bonuses = (pet['bonuses'] as Map<String, dynamic>?) ?? const {};
    final mainBonusPct = (((bonuses[statKey] as num?)?.toDouble() ?? 0.0) * 100)
        .toStringAsFixed(1);

    return _card(
      highlight: active,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GameAssetImage(
                assetPath: GameAssetImage.pet(key),
                width: 40,
                height: 40,
                borderRadius: BorderRadius.circular(10),
                fallback: Icon(
                  Icons.pets,
                  color: active ? AppTheme.gold : AppTheme.sand,
                  size: 22,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.petName(key),
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              if (active)
                Container(
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E8B6E),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    s.activePetBadge,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            unlocked
                ? '${s.level} $level / $maxLevel · ${s.stat(statKey)} +$mainBonusPct%'
                : '${s.stat(statKey)} · $shards / $recruitShards',
            style: const TextStyle(color: AppTheme.sand, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (!unlocked)
                Expanded(
                  child: ElevatedButton(
                    onPressed: shards >= recruitShards
                        ? () async {
                            final updated =
                                await context.read<CityCubit>().unlockPet(key);
                            if (mounted && updated != null) {
                              setState(() => _data = updated);
                            }
                          }
                        : null,
                    child: Text(s.unlockPetLabel(recruitShards)),
                  ),
                )
              else ...[
                Expanded(
                  child: ElevatedButton(
                    onPressed: nextFood != null && petFood >= nextFood
                        ? () async {
                            final updated =
                                await context.read<CityCubit>().feedPet(key);
                            if (mounted && updated != null) {
                              setState(() => _data = updated);
                            }
                          }
                        : null,
                    child: Text(
                      nextFood == null ? s.maxLevel : s.feedPetLabel(nextFood),
                    ),
                  ),
                ),
                if (!active) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () async {
                      final updated =
                          await context.read<CityCubit>().activatePet(key);
                      if (mounted && updated != null) {
                        setState(() => _data = updated);
                      }
                    },
                    child: Text(s.activatePetLabel),
                  ),
                ],
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildShopTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final wallet = (data['wallet'] as Map<String, dynamic>?) ?? const {};
    final hunt = (data['hunt'] as Map<String, dynamic>?) ?? const {};
    final tokens = (wallet['hunt_tokens'] as num?)?.toInt() ?? 0;
    final shop = (data['shop'] as List? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: [
        _walletBanner(
          s,
          wallet,
          (hunt['arrows_remaining'] as num?)?.toInt() ?? 0,
          (hunt['daily_arrows'] as num?)?.toInt() ?? 20,
        ),
        const SizedBox(height: 12),
        for (final item in shop) ...[
          _card(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.huntShopName((item['key'] as String?) ?? ''),
                        style: const TextStyle(
                          color: AppTheme.ivory,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${s.huntTokensLabel}: ${item['cost_tokens']}',
                        style: const TextStyle(color: AppTheme.sand, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                ElevatedButton(
                  onPressed: tokens >= ((item['cost_tokens'] as num?)?.toInt() ?? 0)
                      ? () async {
                          final updated = await context
                              .read<CityCubit>()
                              .buyHuntShopItem((item['key'] as String?) ?? '');
                          if (mounted && updated != null) {
                            setState(() => _data = updated);
                          }
                        }
                      : null,
                  child: Text('${item['cost_tokens']}'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _walletBanner(
    AppStrings s,
    Map<String, dynamic> wallet,
    int arrowsRemaining,
    int dailyArrows,
  ) {
    return _card(
      child: Row(
        children: [
          Expanded(
            child: _miniPill(
              Icons.gps_fixed,
              s.dailyArrowsLabel,
              '$arrowsRemaining/$dailyArrows',
            ),
          ),
          Expanded(
            child: _miniPill(
              Icons.restaurant,
              s.petFoodLabel,
              '${wallet['pet_food'] ?? 0}',
            ),
          ),
          Expanded(
            child: _miniPill(
              Icons.stars,
              s.huntTokensLabel,
              '${wallet['hunt_tokens'] ?? 0}',
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniPill(IconData icon, String label, String value) => Column(
        children: [
          Icon(icon, color: AppTheme.gold, size: 18),
          const SizedBox(height: 4),
          Text(
            value,
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              color: Color(0xFFF3CF7A),
              fontWeight: FontWeight.w900,
              fontSize: 14,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppTheme.sand, fontSize: 10),
          ),
        ],
      );

  Widget _card({required Widget child, bool highlight = false}) => Container(
        padding: const EdgeInsetsDirectional.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF152232),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlight ? AppTheme.gold : const Color(0x55D9A441),
            width: highlight ? 1.6 : 1.0,
          ),
        ),
        child: child,
      );
}
