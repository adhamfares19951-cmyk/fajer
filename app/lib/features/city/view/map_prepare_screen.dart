import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/city_destination.dart';
import '../data/guide_step.dart';
import 'guide_spotlight.dart';
import 'map_target.dart';
import 'requirement_line.dart';
import 'shield_dialog.dart';
import 'troop_count_field.dart';
import 'world_map_view.dart';

/// Screen 22: the army that marches on one target of the map.
class MapPrepareScreen extends StatefulWidget {
  const MapPrepareScreen({
    super.key,
    required this.city,
    required this.tile,
    required this.onDispatched,
  });

  final City city;
  final Map<String, dynamic> tile;
  final VoidCallback onDispatched;

  @override
  State<MapPrepareScreen> createState() => _MapPrepareScreenState();
}

class _MapPrepareScreenState extends State<MapPrepareScreen> {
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

  /// The saved army whose tab is lit.
  int _slot = 1;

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

  String get _targetPicture => MapSceneItem.forTile(widget.tile).asset;

  int get _total => _selected.values.fold(0, (a, b) => a + b);

  double get _siegeShare {
    final total = _total;
    if (total <= 0) return 0;
    var siege = 0;
    _selected.forEach((key, n) {
      if (key.startsWith('siege:')) siege += n;
    });
    return siege / total;
  }

  void _setCount(String key, int count) {
    setState(() {
      _selected[key] = count;
      _presetNotice = null;
    });
    _schedulePreview();
  }

  Future<void> _send() async {
    final troops = _troopPayload();
    if (troops.isEmpty) return;
    if (_purpose == 'attack_city') {
      final go = await confirmShieldLoss(context,
          confirmLabel: AppStrings.of(context).get('map_attack'));
      if (!go || !mounted) return;
    }
    final ok = await context.read<CityCubit>().dispatchMarch(
          toX: (widget.tile['x'] as num).toInt(),
          toY: (widget.tile['y'] as num).toInt(),
          purpose: _purpose,
          troops: troops,
          formation: _formation,
          heroId: _heroId,
        );
    if (!mounted || !ok) return;
    Navigator.of(context).pop();
    widget.onDispatched();
  }

  Future<void> _pickHero(List<HeroInfo> heroes) async {
    final s = AppStrings.of(context);
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Kit2Sheet(
        title: s.get('march_pick_hero'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TileGrid(
              columns: 4,
              children: [
                for (final h in heroes)
                  HeroTile(
                    heroKey: h.key,
                    name: s.hero(h.key),
                    rarity: h.rarity,
                    level: h.level,
                    stars: h.stars,
                    onTap: () => Navigator.of(context).pop(h.id),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            GameButton(
              label: s.noHeroSelected,
              onTap: () => Navigator.of(context).pop(0),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _heroId = picked == 0 ? null : picked);
    _schedulePreview();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final guided =
        _purpose == 'attack_pve' && GuideStep.waitsAt(widget.city, 'map');
    final troops = widget.city.troops.where((t) => t.count > 0).toList();
    final heroes = widget.city.heroes.roster
        .where((h) => h.recruited && h.id != null)
        .toList();

    return BlocListener<CityCubit, CityState>(
      listenWhen: (a, b) =>
          b.actionError != null && b.actionError != a.actionError ||
          _sendError != null && b.city != a.city,
      listener: (context, state) {
        final cubit = context.read<CityCubit>();
        final err = state.actionError;
        if (_sendError != null &&
            cubit.lostMarchWentOut(
              toX: (widget.tile['x'] as num).toInt(),
              toY: (widget.tile['y'] as num).toInt(),
              purpose: _purpose,
            )) {
          // The answer was lost on the way, but the army did leave.
          final mine = ModalRoute.of(context);
          Navigator.of(context)
            ..popUntil((route) => route == mine)
            ..pop();
          widget.onDispatched();
        } else if (err != null) {
          setState(
              () => _sendError = s.error(err.code, network: err.isNetwork));
          cubit.clearActionError();
        }
      },
      child: Kit2Screen(
        title: s.get('march_prepare'),
        tabs: troops.isEmpty ? null : _presetTabs(s),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 12),
          children: [
            _banner(s),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: troops.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: RequirementLine(
                        icon: Icons.groups,
                        text: s.noTroopsYet,
                        to: CityDestination.train,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_purpose != 'gather') ...[
                          const SizedBox(height: 8),
                          _heroAndFormations(s, heroes),
                        ],
                        Kit2Section(s.get('march_troops')),
                        for (final t in troops) _troopRow(s, t),
                      ],
                    ),
            ),
          ],
        ),
        bottom: troops.isEmpty ? null : _footer(s, guided),
      ),
    );
  }

  /// The three saved armies; the chosen one is where "save" writes.
  Widget _presetTabs(AppStrings s) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Kit2Tabs<int>(
                  items: [
                    for (final p in _presets)
                      (
                        value: p.slot,
                        label: p.name ??
                            '${s.armyPresetSlot} ${AppStrings.ltr('${p.slot}')}'
                                '${p.isEmpty ? ' (${s.armyPresetEmpty})' : ''}',
                        count: 0,
                      ),
                  ],
                  current: _slot,
                  onChanged: (slot) {
                    setState(() {
                      _slot = slot;
                      _presetNotice = null;
                    });
                    _applyPreset(_presets.firstWhere((p) => p.slot == slot), s);
                  },
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: s.armyPresetSave,
                child: Kit2RoundButton(
                  key: const Key('army_preset_save'),
                  label: s.armyPresetSave,
                  size: 40,
                  onTap: () => _savePreset(_slot, s),
                  child: const Icon(Icons.save_outlined,
                      size: 19, color: Kit2Colors.title),
                ),
              ),
            ],
          ),
          if (_presetNotice != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text(
                _presetNotice!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      );

  Widget _banner(AppStrings s) {
    final x = (widget.tile['x'] as num).toInt();
    final y = (widget.tile['y'] as num).toInt();
    final preview = _preview;
    const line = TextStyle(
      color: AppTheme.ivory,
      fontSize: 13,
      height: 1.5,
      fontWeight: FontWeight.w700,
      shadows: [Shadow(color: Colors.black, blurRadius: 4)],
    );
    return Kit2Banner(
      picture: GameArt.reportBanner(_purpose == 'gather' ? 'gather' : 'siege'),
      height: 92,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              GameAssetImage(
                assetPath: _targetPicture,
                width: 78,
                height: 78,
                decodeWidth: 78,
                fallback: const SizedBox.square(dimension: 78),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mapTargetName(s, widget.tile),
                        style: line.copyWith(
                          color: Kit2Colors.title,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        '${AppStrings.coords(x, y)} · '
                        '${s.mapDistance(mapDistance(widget.city, x, y))}',
                        style: line,
                      ),
                      if (preview != null)
                        Text(
                          '${s.get('march_arrival')} '
                          '${s.formatClock(Duration(seconds: preview.travelSeconds))}',
                          style: line.copyWith(color: const Color(0xFF9FE8A3)),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _heroAndFormations(AppStrings s, List<HeroInfo> heroes) {
    final hero = heroes.where((h) => h.id == _heroId).firstOrNull;
    return LayoutBuilder(builder: (context, box) {
      const gap = 6.0;
      final side = (box.maxWidth - gap * 4) / 5;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (heroes.isNotEmpty) ...[
            SizedBox(
              key: const Key('march_hero'),
              width: side,
              child: hero != null
                  ? HeroTile(
                      heroKey: hero.key,
                      name: s.hero(hero.key),
                      rarity: hero.rarity,
                      level: hero.level,
                      stars: hero.stars,
                      onTap: () => _pickHero(heroes),
                    )
                  : _choice(
                      label: s.noHeroSelected,
                      selected: false,
                      onTap: () => _pickHero(heroes),
                      child: const Icon(Icons.person_add_alt_1,
                          size: 26, color: Kit2Colors.title),
                    ),
            ),
            const SizedBox(width: gap),
          ],
          for (final (i, f) in const [
            'balanced',
            'shield_wall',
            'spearhead',
            'skirmish',
          ].indexed) ...[
            if (i > 0) const SizedBox(width: gap),
            Expanded(
              child: _choice(
                key: Key('formation_$f'),
                label: s.formationName(f),
                selected: _formation == f,
                onTap: () {
                  setState(() => _formation = f);
                  _schedulePreview();
                },
                child: GameAssetImage(
                  assetPath: GameArt.formation(f),
                  fit: BoxFit.cover,
                  decodeWidth: side * 1.4,
                  fallback: const Icon(Icons.grid_view,
                      size: 24, color: Kit2Colors.title),
                ),
              ),
            ),
          ],
        ],
      );
    });
  }

  Widget _choice({
    Key? key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required Widget child,
  }) =>
      Semantics(
        key: key,
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: const Color(0xFF14223A),
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: selected
                        ? const [
                            BoxShadow(color: Color(0x99FFE7A3), blurRadius: 9),
                          ]
                        : null,
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color:
                          selected ? Kit2Colors.title : const Color(0x66D9A441),
                      width: selected ? 2.4 : 1.2,
                    ),
                  ),
                  child: SizedBox.expand(child: child),
                ),
              ),
              const SizedBox(height: 3),
              TwoLineName(
                label,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? Kit2Colors.title : AppTheme.ivory,
              ),
            ],
          ),
        ),
      );

  Widget _troopRow(AppStrings s, TroopStack t) {
    final key = '${t.type}:${t.tier}';
    final count = _selected[key] ?? 0;
    // One tap is one soldier for a handful of them, a hundredth of a large army.
    final step = math.max(1, t.count ~/ 100);
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: const Color(0x99101B2E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x55D9A441)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: ItemTile(
              picture: GameArt.troopTier(t.type, t.tier),
              name: s.troop(t.type),
              rarity: GameArt.gradeRarity(t.tier),
              cornerBadge: '${t.tier}',
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          s.troop(t.type),
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Flexible(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: TroopCountField(
                          key: ValueKey('march_count_$key'),
                          value: count,
                          max: t.count,
                          color: Kit2Colors.title,
                          onChanged: (v) => _setCount(key, v),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    _stepButton(s, Icons.remove, -step, key, count, t.count),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 5,
                          thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 9),
                          overlayShape:
                              const RoundSliderOverlayShape(overlayRadius: 14),
                        ),
                        child: Slider(
                          value: count.toDouble().clamp(0, t.count.toDouble()),
                          max: t.count.toDouble(),
                          activeColor: Kit2Colors.line,
                          inactiveColor: const Color(0xFF05080E),
                          thumbColor: Kit2Colors.title,
                          semanticFormatterCallback: (v) =>
                              formatCount(v.round()),
                          onChanged: (v) => _setCount(key, v.round()),
                        ),
                      ),
                    ),
                    _stepButton(s, Icons.add, step, key, count, t.count),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepButton(AppStrings s, IconData icon, int by, String key, int count,
          int max) =>
      Kit2RoundButton(
        key: ValueKey('march_${by > 0 ? 'add' : 'take'}_$key'),
        label: '${s.enterCount} ${by > 0 ? '+' : '-'}',
        size: 34,
        onTap: () => _setCount(key, (count + by).clamp(0, max)),
        child: Icon(icon, size: 17, color: Kit2Colors.title),
      );

  /// What the army adds up to, and the one button, always in sight.
  Widget _footer(AppStrings s, bool guided) {
    final preview = _preview;
    final cap = widget.city.army.marchCap;
    final total = _total;
    final siege = _purpose == 'gather' ? 0.0 : _siegeShare;
    final siegeColor = siege <= 0.25
        ? const Color(0xFF8BE090)
        : siege <= 0.35
            ? const Color(0xFFF2C14E)
            : const Color(0xFFFF9F97);
    final energy = widget.city.rules.pveEnergyCost;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: const BoxDecoration(
        color: Color(0xF2080E18),
        border: Border(top: BorderSide(color: Color(0x88D9A441))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _line(
            Row(
              children: [
                for (final (i, fact) in [
                  _fact(
                    GameArt.war('march_cap'),
                    '${s.get('march_total')}: '
                    '${AppStrings.ltr('${formatCount(total)} / ${formatCount(cap)}')}',
                    color:
                        total > cap ? const Color(0xFFFF9F97) : AppTheme.ivory,
                  ),
                  // Fighting raiders brings no load home.
                  if (_purpose != 'attack_pve' && preview != null)
                    _fact(
                      GameArt.war('load'),
                      '${s.marchLoad}: ${AppStrings.ltr(formatCount(preview.load))}',
                    ),
                  if (preview != null)
                    _fact(
                      GameArt.war('attack'),
                      '${s.marchSlots}: '
                      '${AppStrings.ltr('${preview.slotsUsed}/${preview.slotsMax}')}',
                    ),
                  if (_purpose == 'attack_pve')
                    _fact(
                      GameArt.war('energy'),
                      '${s.emirEnergy}: '
                      '${AppStrings.ltr('$energy / ${widget.city.emir.energy}')}',
                      color: widget.city.emir.energy < energy
                          ? const Color(0xFFFF9F97)
                          : AppTheme.ivory,
                    ),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 14),
                  fact,
                ],
              ],
            ),
          ),
          if (siege > 0) ...[
            const SizedBox(height: 4),
            _line(
              Text(
                '${s.siegeRatioLabel((siege * 100).round())} · '
                '${s.siegeOptimalHint}',
                style: TextStyle(
                  color: siegeColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Kit2Bar(parts: [(siege, siegeColor)], height: 5),
          ],
          if (preview?.difficulty case final String chance
              when preview!.yourPower != null &&
                  preview.recommendedPower != null) ...[
            const SizedBox(height: 5),
            _line(
              Text(
                '${s.winChance(chance)} · ${s.marchYourPower} '
                '${AppStrings.ltr(formatCount(preview.yourPower!))} / '
                '${s.marchRecommendedPower} '
                '${AppStrings.ltr(formatCount(preview.recommendedPower!))}',
                style: TextStyle(
                  color: switch (chance) {
                    'easy' => Kit2Colors.mine,
                    'even' => Kit2Colors.title,
                    _ => Kit2Colors.theirs,
                  },
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
          if (_sendError != null) ...[
            const SizedBox(height: 7),
            Text(
              _sendError!,
              key: const ValueKey('march_send_error'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFFF9A90),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          SizedBox(height: guided ? 34 : 8),
          GuideSpotlight(
            active: guided,
            circular: false,
            child: BlocSelector<CityCubit, CityState, bool>(
              selector: (state) => state.busy,
              builder: (context, busy) => GameButton(
                key: const Key('march_send'),
                label: preview == null
                    ? s.get('march_go')
                    : '${s.get('march_go')} · '
                        '${s.formatClock(Duration(seconds: preview.travelSeconds))}',
                variant: GameButtonVariant.green,
                height: 50,
                busy: busy,
                onTap: busy || total <= 0 ? null : _send,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// One line that shrinks instead of pushing the troops off the screen.
  Widget _line(Widget child) => Center(
        child: FittedBox(fit: BoxFit.scaleDown, child: child),
      );

  Widget _fact(String picture, String text, {Color color = AppTheme.ivory}) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameAssetImage(
            assetPath: picture,
            width: 20,
            height: 20,
            decodeWidth: 20,
            fallback: const SizedBox(width: 20),
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      );
}
