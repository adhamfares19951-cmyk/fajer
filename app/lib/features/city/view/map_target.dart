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
import 'guide_spotlight.dart';
import 'troop_count_field.dart';
import 'world_map_view.dart';

/// Name and level of a tile, e.g. «لصوص · مستوى 4».
String mapTargetName(AppStrings s, Map<String, dynamic> tile) {
  final data = (tile['data'] as Map?) ?? const {};
  final level = '${s.level}\u00A0${(tile['level'] as num?)?.toInt() ?? 1}';
  return switch (tile['type']) {
    'resource' => '${s.resource('${data['resource'] ?? 'wheat'}')} · $level',
    'enemy' => '${s.enemyName('${data['enemy_key'] ?? 'bandits'}')} · $level',
    'big_raider_camp' => '${s.bigRaiderCampName} · $level',
    _ => '${(tile['city'] as Map?)?['name'] ?? ''}',
  };
}

/// Tiles from my city in a straight line, as the server measures a march.
int mapDistance(City city, int x, int y) =>
    math.sqrt(math.pow(x - city.x, 2) + math.pow(y - city.y, 2)).round();

/// One thing to do with a target.
typedef MapAction = ({
  String? icon,
  IconData fallback,
  String label,
  bool blocked,
  VoidCallback onTap,
});

const _shadow = [Shadow(color: Colors.black, blurRadius: 4)];

BoxDecoration _panel(double radius) => BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xF51B2B47), Color(0xF50B1322)],
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Kit2Colors.line, width: 1.3),
    );

/// Screen 20: round buttons in an arc over the chosen city. The arc moves just enough
/// to keep every button on screen when the city is near an edge.
class MapActionRing extends StatelessWidget {
  const MapActionRing({
    super.key,
    required this.centre,
    required this.area,
    required this.actions,
  });

  /// Middle of the city on screen.
  final Offset centre;

  /// Part of the screen the buttons may use.
  final Rect area;
  final List<MapAction> actions;

  static const buttonSize = Size(76, 78);
  static const _radius = 94.0;

  /// Angle from straight up of each button.
  static List<double> _angles(int count) => switch (count) {
        1 => const [0],
        2 => const [-32, 32],
        3 => const [-54, 0, 54],
        4 => const [-80, -27, 27, 80],
        _ => [for (var i = 0; i < count; i++) -92 + 184 / (count - 1) * i],
      };

  /// Middle of every button, first one on the reading side.
  static List<Offset> places({
    required Offset centre,
    required Rect area,
    required int count,
    required bool rtl,
  }) {
    final spots = [
      for (final angle in _angles(count))
        Offset(
          math.sin(angle * math.pi / 180) * _radius * (rtl ? -1 : 1),
          -math.cos(angle * math.pi / 180) * _radius,
        ),
    ];
    double fit(double at, Iterable<double> offsets, double lo, double hi) {
      final min = lo - offsets.reduce(math.min);
      final max = hi - offsets.reduce(math.max);
      return min > max ? (min + max) / 2 : at.clamp(min, max);
    }

    final inside = Rect.fromLTRB(
      area.left + buttonSize.width / 2,
      area.top + buttonSize.height / 2,
      area.right - buttonSize.width / 2,
      area.bottom - buttonSize.height / 2,
    );
    final at = Offset(
      fit(centre.dx, spots.map((o) => o.dx), inside.left, inside.right),
      fit(centre.dy, spots.map((o) => o.dy), inside.top, inside.bottom),
    );
    return [for (final o in spots) at + o];
  }

  @override
  Widget build(BuildContext context) {
    final spots = places(
      centre: centre,
      area: area,
      count: actions.length,
      rtl: Directionality.of(context) == TextDirection.rtl,
    );
    return Stack(
      children: [
        for (final (i, action) in actions.indexed)
          Positioned(
            left: spots[i].dx - buttonSize.width / 2,
            top: spots[i].dy - buttonSize.height / 2,
            width: buttonSize.width,
            height: buttonSize.height,
            child: MapRoundButton(
              label: action.label,
              picture: action.icon,
              fallback: action.fallback,
              blocked: action.blocked,
              size: 54,
              onTap: action.onTap,
            ),
          ),
      ],
    );
  }
}

/// Round button with a game picture and its name under it.
class MapRoundButton extends StatelessWidget {
  const MapRoundButton({
    super.key,
    required this.label,
    required this.onTap,
    this.picture,
    this.fallback = Icons.circle_outlined,
    this.size = 46,
    this.blocked = false,
    this.lit = false,
  });

  final String label;
  final VoidCallback onTap;

  /// Null for an action with no picture in the pack; [fallback] is drawn.
  final String? picture;
  final IconData fallback;

  final double size;

  /// Faded, but still tells why when tapped.
  final bool blocked;

  /// Glows while what it opens is on.
  final bool lit;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(
                opacity: blocked ? .5 : 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: lit
                        ? const [
                            BoxShadow(
                                color: Color(0xFF5CE1E6),
                                blurRadius: 10,
                                spreadRadius: 1),
                          ]
                        : null,
                  ),
                  child: Kit2RoundButton(
                    label: label,
                    onTap: onTap,
                    size: size,
                    child: picture == null
                        ? Icon(fallback,
                            size: size * .54, color: Kit2Colors.title)
                        : GameAssetImage(
                            assetPath: picture!,
                            width: size * .62,
                            height: size * .62,
                            decodeWidth: size * .62,
                            fallback: Icon(fallback,
                                size: size * .5, color: Kit2Colors.title),
                          ),
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.only(top: 1),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: const Color(0xB30A111C),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontSize: 11.5,
                      height: 1.4,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

/// Facts about the chosen city, along the foot of the screen.
class MapCityCard extends StatelessWidget {
  const MapCityCard({super.key, required this.city, required this.tile});

  final City city;
  final Map<String, dynamic> tile;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final info = (tile['city'] as Map?) ?? const {};
    final mine = info['is_mine'] == true;
    final x = (tile['x'] as num).toInt();
    final y = (tile['y'] as num).toInt();
    final tag = mine ? city.alliance?.tag : info['alliance_tag'];
    const line = TextStyle(color: AppTheme.sand, fontSize: 12.5, height: 1.5);
    return Container(
      key: const Key('map_city_card'),
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      padding: const EdgeInsets.all(9),
      decoration: _panel(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: GameAssetImage(
              assetPath: GameArt.playerAvatar((info['id'] as num?)?.toInt(),
                  isMe: mine),
              width: 62,
              height: 62,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              decodeWidth: 62,
              fallback:
                  const Icon(Icons.person, size: 40, color: Kit2Colors.title),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          mapTargetName(s, tile),
                          style: TextStyle(
                            color: mine
                                ? Kit2Colors.mine
                                : info['is_ally'] == true
                                    ? Kit2Colors.info
                                    : Kit2Colors.title,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    if (info['shielded'] == true) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.shield,
                          size: 16,
                          color: const Color(0xFF5CE1E6),
                          semanticLabel: s.shield),
                    ],
                  ],
                ),
                Text(
                  [
                    if (tag != null) AppStrings.ltr('[$tag]'),
                    s.mapPalaceOf((info['palace_level'] as num?)?.toInt() ?? 1),
                    '${s.power}: ${s.exactAmount((info['power'] as num?) ?? 0)}',
                  ].join(' · '),
                  style: line,
                ),
                Text(
                  [
                    AppStrings.coords(x, y),
                    if (!mine) s.mapDistance(mapDistance(city, x, y)),
                  ].join(' · '),
                  style: line,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Screen 21: a camp or a field, with what the server knows about it and one button.
class MapTargetCard extends StatefulWidget {
  const MapTargetCard({
    super.key,
    required this.city,
    required this.tile,
    required this.action,
    this.energyCost,
    this.guided = false,
  });

  final City city;
  final Map<String, dynamic> tile;
  final MapAction action;
  final int? energyCost;
  final bool guided;

  @override
  State<MapTargetCard> createState() => _MapTargetCardState();
}

class _MapTargetCardState extends State<MapTargetCard> {
  static const _picture = 148.0;

  MarchPreview? _preview;

  @override
  void initState() {
    super.initState();
    if (widget.tile['type'] == 'enemy') _compare();
  }

  /// The server's own estimate, for every soldier at home.
  Future<void> _compare() async {
    final troops = [
      for (final t in widget.city.troops)
        if (t.count > 0) {'type': t.type, 'tier': t.tier, 'count': t.count},
    ];
    if (troops.isEmpty) return;
    MarchPreview? preview;
    try {
      preview = await context.read<CityCubit>().previewMarch(
            toX: (widget.tile['x'] as num).toInt(),
            toY: (widget.tile['y'] as num).toInt(),
            purpose: 'attack_pve',
            troops: troops,
            formation: 'balanced',
            heroId: null,
          );
    } catch (_) {
      // The card says less; attacking still works.
    }
    if (mounted && preview != null) setState(() => _preview = preview);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final tile = widget.tile;
    final x = (tile['x'] as num).toInt();
    final y = (tile['y'] as num).toInt();
    final cost = widget.energyCost;
    final energy = widget.city.emir.energy;

    return Stack(
      key: const Key('map_target_card'),
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(10, _picture * .62, 10, 10),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          decoration: _panel(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: _picture * .36),
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: _picture),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        // The level goes under the name.
                        mapTargetName(s, tile).replaceFirst(' · ', '\n'),
                        style: const TextStyle(
                          color: Kit2Colors.title,
                          fontSize: 17,
                          height: 1.25,
                          fontWeight: FontWeight.w900,
                          shadows: _shadow,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${AppStrings.coords(x, y)} · '
                        '${s.mapDistance(mapDistance(widget.city, x, y))}',
                        style: const TextStyle(
                            color: AppTheme.sand, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ),
              if (tile['type'] == 'resource') ..._rewards(s),
              if (_preview case final p? when p.recommendedPower != null)
                ..._powers(s, p),
              SizedBox(height: widget.guided ? 32 : 10),
              GuideSpotlight(
                active: widget.guided,
                circular: false,
                child: GameButton(
                  label: widget.action.label,
                  // Still says why when it is tapped.
                  variant: widget.action.blocked
                      ? GameButtonVariant.gold
                      : GameButtonVariant.green,
                  height: 50,
                  leading: cost == null
                      ? null
                      : _EnergyCost(cost: cost, enough: energy >= cost),
                  onTap: widget.action.onTap,
                ),
              ),
              if (cost != null) ...[
                const SizedBox(height: 5),
                Text(
                  '${s.emirEnergy}: '
                  '${AppStrings.ltr('$energy / ${widget.city.emir.maxEnergy}')}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color:
                        energy < cost ? const Color(0xFFFF9F97) : AppTheme.sand,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
        PositionedDirectional(
          top: 0,
          end: 14,
          child: IgnorePointer(
            child: GameAssetImage(
              assetPath: MapSceneItem.forTile(tile).asset,
              width: _picture,
              height: _picture,
              decodeWidth: _picture,
              fallback: const SizedBox.square(dimension: _picture),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _rewards(AppStrings s) {
    final key = '${(widget.tile['data'] as Map?)?['resource'] ?? 'wheat'}';
    return [
      Kit2Section(s.get('target_rewards')),
      TileGrid(
        columns: 5,
        children: [
          ItemTile(
            picture: GameArt.resource(key),
            name: s.resource(key),
            rarity: GameArt.resourceRarity(key),
            top: s.compactAmount((widget.tile['remaining'] as num?) ?? 0),
          ),
        ],
      ),
    ];
  }

  List<Widget> _powers(AppStrings s, MarchPreview p) {
    Widget power(String label, int value, Color color) => Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              AppStrings.ltr(formatCount(value)),
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        );
    final chance = p.difficulty ?? 'hard';
    final good = switch (chance) {
      'easy' => true,
      'even' => null,
      _ => false,
    };
    return [
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xCC080E18),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(
          children: [
            power(s.get('target_power'), p.recommendedPower!, Kit2Colors.title),
            const SizedBox(height: 3),
            power(
              s.get('target_my_power'),
              p.yourPower ?? 0,
              switch (good) {
                true => Kit2Colors.mine,
                null => Kit2Colors.title,
                false => Kit2Colors.theirs,
              },
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Center(child: Kit2Chip(s.winChance(chance), good: good, arrow: true)),
    ];
  }
}

class _EnergyCost extends StatelessWidget {
  const _EnergyCost({required this.cost, required this.enough});

  final int cost;
  final bool enough;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameAssetImage(
            assetPath: GameArt.war('energy'),
            width: 22,
            height: 22,
            decodeWidth: 22,
            fallback: const Icon(Icons.bolt, size: 18, color: Colors.white),
          ),
          const SizedBox(width: 3),
          Text(
            '$cost',
            style: TextStyle(
              color: enough ? Colors.white : const Color(0xFFFFB0A8),
              fontSize: 15,
              fontWeight: FontWeight.w900,
              shadows: _shadow,
            ),
          ),
        ],
      );
}
