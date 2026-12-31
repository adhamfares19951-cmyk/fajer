import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import 'reconnect_reload.dart';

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

class _PetsHuntScreenState extends State<PetsHuntScreen>
    with ReconnectReload {
  @override
  void reloadAfterReconnect() {
    if (_runId == null) _load();
  }

  late PetsHuntTab _tab = widget.initialTab;
  String? _selectedPetKey;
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

  /// Why the last load failed.
  ApiException? _error;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<CityCubit>().fetchPets();
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiException.of(e);
        _loading = false;
      });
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
    final endMs = ((last['appear_ms'] as num).toInt()) +
        ((last['duration_ms'] as num).toInt()) +
        600;

    // Decode the art before the first animal runs in.
    for (final key in {
      'hunt_valley_bg',
      for (final t in rawTargets) '${t['animal']}',
    }) {
      unawaited(precacheImage(AssetImage(GameArt.hunt(key)), context,
          onError: (_, __) {}));
    }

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
      builder: (ctx) => GameDialog(
        title: s.huntSummary,
        actions: [
          GameButton(
            label: s.ok,
            variant: GameButtonVariant.green,
            onTap: () => Navigator.of(ctx).pop(),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _statRow(s.pointsLabel((result['points'] as num?)?.toInt() ?? 0),
                '${s.hitLabel}: ${result['hits'] ?? 0} · ${s.bullseyeLabel}: ${result['bullseyes'] ?? 0}'),
            const SizedBox(height: 8),
            _statRow(s.petFoodLabel, AppStrings.ltr('+${s.exactAmount(food)}')),
            const SizedBox(height: 4),
            _statRow(s.huntTokensLabel, AppStrings.ltr('+${s.exactAmount(tokens)}')),
            if (rewards['pet_shard'] != null) ...[
              const SizedBox(height: 4),
              _statRow(
                s.petName((rewards['pet_shard']['key'] as String?) ?? ''),
                AppStrings.ltr('+${rewards['pet_shard']['qty'] ?? 1}'),
              ),
            ],
          ],
        ),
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

  Map<String, dynamic>? _resolveSelectedPet(List<Map<String, dynamic>> pets) {
    if (pets.isEmpty) return null;
    if (_selectedPetKey != null) {
      for (final p in pets) {
        if (p['key'] == _selectedPetKey) return p;
      }
    }
    for (final p in pets) {
      if (p['active'] == true) return p;
    }
    for (final p in pets) {
      if (p['unlocked'] == true) return p;
    }
    return pets.first;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final data = _data;
    final pets = data == null
        ? const <Map<String, dynamic>>[]
        : (data['pets'] as List? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    final selectedPet = _resolveSelectedPet(pets);

    Widget? bottomBar;
    if (!_loading &&
        data != null &&
        _tab == PetsHuntTab.pets &&
        selectedPet != null) {
      bottomBar = _buildPetsBottomBar(context, s, data, selectedPet);
    }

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
      child: Kit2Screen(
        title: s.petsHuntTitle,
        trailing: Kit2RoundButton(
          label: s.petsHuntTitle,
          size: 36,
          onTap: _runId == null ? _load : null,
          child: const Icon(Icons.refresh, size: 18, color: Kit2Colors.title),
        ),
        tabs: Kit2Tabs<PetsHuntTab>(
          current: _tab,
          items: [
            (value: PetsHuntTab.hunt, label: s.tabHunt, count: 0),
            (value: PetsHuntTab.pets, label: s.tabPets, count: 0),
            (value: PetsHuntTab.shop, label: s.tabHuntShop, count: 0),
          ],
          onChanged: (t) => setState(() => _tab = t),
        ),
        bottom: bottomBar,
        body: _loading || data == null
            ? _error != null
                ? Kit2LoadError(
                    message:
                        s.error(_error!.code, network: _error!.isNetwork),
                    onRetry: _load,
                  )
                : const Center(
                    child: CircularProgressIndicator(color: AppTheme.gold),
                  )
            : switch (_tab) {
                PetsHuntTab.hunt => _buildHuntTab(context, data),
                PetsHuntTab.pets => _buildPetsTab(context, data, pets, selectedPet),
                PetsHuntTab.shop => _buildShopTab(context, data),
              },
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
                      const Icon(Icons.emoji_events,
                          color: AppTheme.gold, size: 20),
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
                  GameButton(
                    label: '${s.startHunt} ($arrowsRemaining/$dailyArrows)',
                    icon: Icons.gps_fixed,
                    onTap: arrowsRemaining > 0 ? _startWave : null,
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
            height: _HuntAnimal.height * 3,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                // The grass is the lower half of the valley: keep all three
                // lanes on it, so nothing runs across the sky.
                final lastTop = constraints.maxHeight - _HuntAnimal.height;
                final laneTop = lastTop * 0.4;
                final laneStep = (lastTop - laneTop) / 2;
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
                      left: progress * (w - _HuntAnimal.width),
                      top: laneTop + lane * laneStep,
                      child: GestureDetector(
                        onTap: () => _onTapTarget(t),
                        behavior: HitTestBehavior.opaque,
                        child: _HuntAnimal(
                          animal: animal,
                          name: s.animalName(animal),
                          rare: rare,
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
                            assetPath: GameArt.hunt('hunt_valley_bg'),
                            fit: BoxFit.cover,
                            decodeWidth: MediaQuery.sizeOf(context).width,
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

  Widget _buildPetsBottomBar(
    BuildContext context,
    AppStrings s,
    Map<String, dynamic> data,
    Map<String, dynamic> pet,
  ) {
    final wallet = (data['wallet'] as Map<String, dynamic>?) ?? const {};
    final petFood = (wallet['pet_food'] as num?)?.toInt() ?? 0;
    final key = (pet['key'] as String?) ?? '';
    final unlocked = (pet['unlocked'] as bool?) ?? false;
    final shards = (pet['shards'] as num?)?.toInt() ?? 0;
    final recruitShards = (pet['recruit_shards'] as num?)?.toInt() ?? 10;
    final nextFood = (pet['next_food_cost'] as num?)?.toInt();

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: const BoxDecoration(
        color: Color(0xF50A1220),
        border: Border(top: BorderSide(color: Color(0x44D9A441))),
      ),
      child: Row(
        children: [
          Expanded(
            child: !unlocked
                ? GameButton(
                    label: s.unlockPetLabel(recruitShards),
                    variant: GameButtonVariant.green,
                    height: 46,
                    enabled: shards >= recruitShards,
                    onTap: () async {
                      final updated =
                          await context.read<CityCubit>().unlockPet(key);
                      if (mounted && updated != null) {
                        setState(() => _data = updated);
                      }
                    },
                  )
                : GameButton(
                    label: nextFood == null
                        ? s.maxLevel
                        : s.feedPetLabel(nextFood),
                    variant: GameButtonVariant.green,
                    height: 46,
                    enabled: nextFood != null && petFood >= nextFood,
                    onTap: () async {
                      final updated =
                          await context.read<CityCubit>().feedPet(key);
                      if (mounted && updated != null) {
                        setState(() => _data = updated);
                      }
                    },
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GameButton(
              label: s.goToHunt,
              icon: Icons.gps_fixed,
              variant: GameButtonVariant.gold,
              height: 46,
              onTap: () => setState(() => _tab = PetsHuntTab.hunt),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPetsTab(
    BuildContext context,
    Map<String, dynamic> data,
    List<Map<String, dynamic>> pets,
    Map<String, dynamic>? selectedPet,
  ) {
    final s = AppStrings.of(context);
    final wallet = (data['wallet'] as Map<String, dynamic>?) ?? const {};
    final hunt = (data['hunt'] as Map<String, dynamic>?) ?? const {};

    if (selectedPet == null) {
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _walletBanner(
            s,
            wallet,
            (hunt['arrows_remaining'] as num?)?.toInt() ?? 0,
            (hunt['daily_arrows'] as num?)?.toInt() ?? 20,
          ),
        ],
      );
    }

    final key = (selectedPet['key'] as String?) ?? '';
    final unlocked = (selectedPet['unlocked'] as bool?) ?? false;
    final active = (selectedPet['active'] as bool?) ?? false;
    final level = (selectedPet['level'] as num?)?.toInt() ?? 1;
    final maxLevel = (selectedPet['max_level'] as num?)?.toInt() ?? 60;
    final shards = (selectedPet['shards'] as num?)?.toInt() ?? 0;
    final recruitShards = (selectedPet['recruit_shards'] as num?)?.toInt() ?? 10;
    final statKey = (selectedPet['stat'] as String?) ?? '';
    final bonuses =
        (selectedPet['bonuses'] as Map<String, dynamic>?) ?? const {};
    final mainBonusPct = (((bonuses[statKey] as num?)?.toDouble() ?? 0.0) * 100)
        .toStringAsFixed(1);
    final progress = unlocked
        ? (maxLevel <= 0 ? 1.0 : (level / maxLevel).clamp(0.0, 1.0))
        : (recruitShards <= 0 ? 0.0 : (shards / recruitShards).clamp(0.0, 1.0));

    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        // Large pet showcase on inside_mews
        SizedBox(
          height: 162,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GameAssetImage(
                assetPath: GameArt.buildingInterior('mews')!,
                fit: BoxFit.cover,
                decodeWidth: MediaQuery.sizeOf(context).width,
                fallback: const ColoredBox(color: Color(0xFF101C2C)),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x5508101C),
                      Color(0x1808101C),
                      Color(0xEB0A1220),
                    ],
                    stops: [0.0, 0.45, 1.0],
                  ),
                ),
              ),
              Positioned.fill(
                top: 8,
                bottom: 26,
                child: Center(
                  child: Opacity(
                    opacity: unlocked ? 1.0 : 0.45,
                    child: Image.asset(
                      GameArt.pet(key),
                      fit: BoxFit.contain,
                      cacheWidth: 320,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.pets,
                        color: Kit2Colors.title,
                        size: 72,
                      ),
                    ),
                  ),
                ),
              ),
              // Active badge or Activate button
              PositionedDirectional(
                top: 8,
                end: 10,
                child: active
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xE62E8B6E),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Kit2Colors.mine),
                        ),
                        child: Text(
                          s.activePetBadge,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      )
                    : unlocked
                        ? SizedBox(
                            height: 34,
                            child: GameButton(
                              label: s.activatePetLabel,
                              variant: GameButtonVariant.green,
                              height: 34,
                              onTap: () async {
                                final updated = await context
                                    .read<CityCubit>()
                                    .activatePet(key);
                                if (mounted && updated != null) {
                                  setState(() => _data = updated);
                                }
                              },
                            ),
                          )
                        : const SizedBox.shrink(),
              ),
              // Pet name & level on bottom edge
              Positioned(
                left: 12,
                right: 12,
                bottom: 6,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.petName(key),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Kit2Colors.title,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xCC0A1220),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0x88D9A441)),
                      ),
                      child: Text(
                        unlocked
                            ? '${s.level} $level / $maxLevel'
                            : '$shards / $recruitShards',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: AppTheme.ivory,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Progress bar
              Kit2Bar(
                height: 7,
                parts: [(progress, unlocked ? Kit2Colors.mine : Kit2Colors.line)],
              ),
              const SizedBox(height: 6),
              // Compact wallet strip
              _walletBanner(
                s,
                wallet,
                (hunt['arrows_remaining'] as num?)?.toInt() ?? 0,
                (hunt['daily_arrows'] as num?)?.toInt() ?? 20,
              ),
              const SizedBox(height: 4),
              // Skills / bonuses
              Kit2Section(s.heroSkills),
              _card(
                highlight: active,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (bonuses.isEmpty)
                      Row(
                        children: [
                          const Icon(Icons.auto_awesome,
                              size: 16, color: Kit2Colors.line),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.stat(statKey),
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Text(
                            AppStrings.ltr('+$mainBonusPct%'),
                            style: const TextStyle(
                              color: Kit2Colors.mine,
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      )
                    else
                      for (final e in bonuses.entries)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              const Icon(Icons.auto_awesome,
                                  size: 16, color: Kit2Colors.line),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  s.stat(e.key),
                                  style: const TextStyle(
                                    color: AppTheme.ivory,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Text(
                                AppStrings.ltr(
                                    '+${(((e.value as num?)?.toDouble() ?? 0.0) * 100).toStringAsFixed(1)}%'),
                                style: const TextStyle(
                                  color: Kit2Colors.mine,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              // Pet selector row
              Kit2Section(s.tabPets),
              const SizedBox(height: 2),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final pet in pets)
                    Builder(
                      builder: (_) {
                        final pKey = (pet['key'] as String?) ?? '';
                        final pUnlocked = (pet['unlocked'] as bool?) ?? false;
                        final pActive = (pet['active'] as bool?) ?? false;
                        final isSelected = pKey == key;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedPetKey = pKey),
                          child: SizedBox(
                            width: 60,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0E1A28),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isSelected
                                          ? Colors.white
                                          : pActive
                                              ? Kit2Colors.mine
                                              : const Color(0x55D9A441),
                                      width: isSelected ? 2.2 : 1.2,
                                    ),
                                  ),
                                  child: _PetPicture(
                                    petKey: pKey,
                                    locked: !pUnlocked,
                                    size: 48,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                TwoLineName(
                                  s.petName(pKey),
                                  fontSize: 10.5,
                                  color: isSelected
                                      ? Kit2Colors.title
                                      : AppTheme.ivory,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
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
                        '${s.huntTokensLabel}: ${s.exactAmount((item['cost_tokens'] as num?) ?? 0)}',
                        style:
                            const TextStyle(color: AppTheme.sand, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                GameButton(
                  label: s.exactAmount((item['cost_tokens'] as num?) ?? 0),
                  height: 38,
                  onTap: tokens >= ((item['cost_tokens'] as num?)?.toInt() ?? 0)
                      ? () async {
                          final updated = await context
                              .read<CityCubit>()
                              .buyHuntShopItem((item['key'] as String?) ?? '');
                          if (mounted && updated != null) {
                            setState(() => _data = updated);
                          }
                        }
                      : null,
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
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
              s.exactAmount((wallet['pet_food'] as num?) ?? 0),
            ),
          ),
          Expanded(
            child: _miniPill(
              Icons.stars,
              s.huntTokensLabel,
              s.exactAmount((wallet['hunt_tokens'] as num?) ?? 0),
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniPill(IconData icon, String label, String value) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: AppTheme.gold, size: 15),
              const SizedBox(width: 4),
              Text(
                value,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  color: Color(0xFFF3CF7A),
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppTheme.sand, fontSize: 10),
          ),
        ],
      );

  Widget _card({
    required Widget child,
    bool highlight = false,
    EdgeInsetsGeometry padding = const EdgeInsets.all(12),
  }) =>
      Container(
        padding: padding,
        decoration: BoxDecoration(
          color: const Color(0xFF0E1A28),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: highlight ? Kit2Colors.mine : const Color(0x44D9A441),
            width: highlight ? 1.4 : 1,
          ),
        ),
        child: child,
      );
}

/// One running animal: its picture on the valley, with the name under it.
class _HuntAnimal extends StatelessWidget {
  const _HuntAnimal({
    required this.animal,
    required this.name,
    required this.rare,
  });

  static const double width = 96;
  static const double height = 88;

  /// Animals run from left to right; these pictures face left.
  static const _facesLeft = {'white_oryx'};

  final String animal;
  final String name;
  final bool rare;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: height,
        child: Column(
          children: [
            Expanded(
              child: Transform.flip(
                flipX: _facesLeft.contains(animal),
                child: GameAssetImage(
                  assetPath: GameArt.hunt(animal),
                  width: width,
                  decodeWidth: width,
                  fallback: Icon(
                    rare ? Icons.auto_awesome : Icons.pets,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
              ),
            ),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: rare ? const Color(0xFFFFE082) : Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                shadows: const [Shadow(blurRadius: 4), Shadow(blurRadius: 2)],
              ),
            ),
          ],
        ),
      );
}

/// A pet's picture; faded, with a lock on it, until the player unlocks the pet.
class _PetPicture extends StatelessWidget {
  const _PetPicture({
    required this.petKey,
    required this.locked,
    this.size = 84,
  });

  final String petKey;
  final bool locked;
  final double size;

  @override
  Widget build(BuildContext context) {
    final picture = GameAssetImage(
      assetPath: GameArt.pet(petKey),
      width: size,
      height: size,
      decodeWidth: size,
      fallback: Icon(Icons.pets, color: AppTheme.sand, size: size * 0.48),
    );
    if (!locked) return picture;

    return Stack(
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: .4,
          child: ColorFiltered(
            colorFilter: const ColorFilter.matrix([
              .2126, .7152, .0722, 0, 0, //
              .2126, .7152, .0722, 0, 0, //
              .2126, .7152, .0722, 0, 0, //
              0, 0, 0, 1, 0, //
            ]),
            child: picture,
          ),
        ),
        Container(
          width: (size * 0.42).clamp(24.0, 34.0),
          height: (size * 0.42).clamp(24.0, 34.0),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xE6101923),
            border: Border.all(color: AppTheme.gold, width: 1.4),
          ),
          child: Icon(Icons.lock,
              size: (size * 0.24).clamp(14.0, 18.0), color: AppTheme.gold),
        ),
      ],
    );
  }
}
