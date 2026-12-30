import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/emir_portrait.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../../reinforcement/data/reinforcement_repository.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import 'world_map_marches.dart';

/// The Emir, his energy and the city's resources over the map, as over the city.
class MapTopBar extends StatelessWidget {
  const MapTopBar({super.key, required this.state, required this.onAvatar});

  final CityState state;
  final VoidCallback onAvatar;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final resources = [
      for (final stock in city.resources)
        if (stock.type != 'iron' ||
            city.palaceLevel >= 15 ||
            state.amountOf(stock) > 0)
          stock,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: s.emirTab,
            excludeSemantics: true,
            child: GestureDetector(
              key: const Key('map_emir'),
              onTap: onAvatar,
              child: Container(
                width: 54,
                height: 54,
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Kit2Colors.title,
                      Kit2Colors.line,
                      Color(0xFF7D5413)
                    ],
                  ),
                ),
                child: const ClipOval(child: EmirPortrait.face()),
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          city.name,
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            shadows: [
                              Shadow(color: Colors.black, blurRadius: 6)
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 96,
                      child: _Pill(
                        label: s.emirEnergy,
                        icon: GameAssetImage(
                          assetPath: GameArt.war('energy'),
                          width: 18,
                          height: 18,
                          decodeWidth: 18,
                          fallback: const Icon(Icons.bolt,
                              size: 15, color: Kit2Colors.title),
                        ),
                        text: AppStrings.ltr(
                            '${city.emir.energy}/${city.emir.maxEnergy}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    for (final (i, stock) in resources.indexed) ...[
                      if (i > 0) const SizedBox(width: 3),
                      Expanded(
                        child: _Pill(
                          label: s.resource(stock.type),
                          icon: ResourceIcon(stock.type, size: 15),
                          text: s.compactAmount(state.amountOf(stock)),
                          color: state.amountOf(stock) > stock.capacity
                              ? GameResourceBar.overCapacityTextColor
                              : AppTheme.ivory,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.icon,
    required this.text,
    this.color = AppTheme.ivory,
  });

  final String label;
  final Widget icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$label $text',
        excludeSemantics: true,
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: const Color(0xE60A1220),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0x99D9A441)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                icon,
                const SizedBox(width: 3),
                Text(
                  text,
                  style: TextStyle(
                    color: color,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// One row for each march; past the second the rest fold away.
class MapMarchRows extends StatefulWidget {
  const MapMarchRows({
    super.key,
    required this.marches,
    required this.now,
    required this.targetName,
  });

  final List<MarchInfo> marches;
  final DateTime now;

  /// Name of what stands where a march goes, or null when it is not known here.
  final String? Function(MarchInfo march) targetName;

  @override
  State<MapMarchRows> createState() => _MapMarchRowsState();
}

class _MapMarchRowsState extends State<MapMarchRows> {
  static const _shown = 2;

  bool _open = false;

  Future<void> _recall(MarchInfo march) async {
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final err = await context.read<CityCubit>().recallMarch(march.id);
    if (!mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(err == null
            ? s.marchRecalled
            : (err == 'already_arrived'
                ? s.marchAlreadyArrived
                : s.error(err))),
      ));
  }

  Future<void> _withdraw(MarchInfo march) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final messenger = ScaffoldMessenger.of(context);
    var text = s.reinforceWithdrawn;
    try {
      await context.read<ReinforcementRepository>().withdraw(march.id);
      await cubit.load();
    } on ApiException catch (e) {
      text = s.error(e.code, network: e.isNetwork);
    }
    if (!mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final all = widget.marches;
    final rest = all.length - _shown;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in _open ? all : all.take(_shown)) _row(s, m),
        if (rest > 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              button: true,
              child: GestureDetector(
                key: const Key('marches_more'),
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Kit2Badge(
                    _open
                        ? s.get('march_less')
                        : s.fill('march_more', AppStrings.ltr('$rest')),
                    color: Kit2Colors.title,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _row(AppStrings s, MarchInfo m) {
    final left = m.leftAt(widget.now);
    final standing =
        m.isGarrisoned || (m.isRallyWaiting && left == Duration.zero);
    final motion = MarchMotion.of(m, widget.now);
    final color = marchColor(m);
    final target = widget.targetName(m) ?? AppStrings.coords(m.toX, m.toY);
    return Container(
      key: ValueKey('march_row_${m.id}'),
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsetsDirectional.fromSTEB(8, 5, 6, 6),
      decoration: BoxDecoration(
        color: const Color(0xE60B1424),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0x99D9A441)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    '${s.marchPurpose(m.purpose)} · $target',
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontSize: 12.5,
                      height: 1.3,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    standing
                        ? s.marchStatus(m.status)
                        : '${s.marchStatus(m.status)} ${s.formatClock(left)}',
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (marchMoves(m)) ...[
                  const SizedBox(height: 3),
                  Kit2Bar(parts: [(motion.progress, color)], height: 5),
                ],
              ],
            ),
          ),
          if (m.canRecall && left > Duration.zero) ...[
            const SizedBox(width: 6),
            GameButton(
              label: s.marchRecall,
              height: 34,
              onTap: () => _recall(m),
            ),
          ] else if (m.canWithdraw) ...[
            const SizedBox(width: 6),
            GameButton(
              label: s.reinforceWithdraw,
              height: 34,
              onTap: () => _withdraw(m),
            ),
          ],
        ],
      ),
    );
  }
}

/// What happened to a march between two answers of the server.
enum MarchNews { arrived, home }

/// Marches that reached their target or their city. A recalled march never arrived, and
/// nothing is news on the first answer after the app opens.
List<(MarchInfo march, MarchNews news)> marchNews(
  List<MarchInfo> before,
  List<MarchInfo> after,
  DateTime now,
) {
  final later = {for (final m in after) m.id: m};
  // The clocks may differ by a moment.
  bool past(DateTime at) => !now.add(const Duration(seconds: 2)).isBefore(at);
  return [
    for (final old in before)
      if (old.status == 'marching' &&
          later[old.id]?.status != 'marching' &&
          past(old.arrivesAt))
        (later[old.id] ?? old, MarchNews.arrived)
      else if (old.status == 'returning' &&
          !later.containsKey(old.id) &&
          past(old.nextMilestone))
        (old, MarchNews.home),
  ];
}

/// Points from the edge of the screen to the player's city, with how far it is.
class MapHomeArrow extends StatelessWidget {
  const MapHomeArrow({
    super.key,
    required this.angle,
    required this.distance,
    required this.palaceLevel,
    required this.onTap,
  });

  /// Direction on screen, 0 to the right and growing clockwise.
  final double angle;
  final int distance;
  final int palaceLevel;
  final VoidCallback onTap;

  static const size = Size(58, 82);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Semantics(
      button: true,
      label: '${s.mapMyCity} · ${s.mapDistance(distance)}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            SizedBox.square(
              dimension: 58,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.rotate(
                    angle: angle,
                    child: const Align(
                      alignment: Alignment.centerRight,
                      child: CustomPaint(
                          size: Size(11, 18), painter: _TipPainter()),
                    ),
                  ),
                  Container(
                    width: 42,
                    height: 42,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xF01F6B34),
                      border: Border.all(color: Kit2Colors.title, width: 1.6),
                    ),
                    child: GameAssetImage(
                      assetPath: GameArt.mapCastle(palaceLevel),
                      decodeWidth: 36,
                      fallback: const Icon(Icons.home,
                          size: 22, color: Kit2Colors.title),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  color: const Color(0xD90A111C),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: FittedBox(
                  child: Text(
                    AppStrings.ltr('$distance'),
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontSize: 12,
                      height: 1.3,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Where the arrow stands inside [area] when [target] is out of [visible], or null
  /// while it is in view.
  static ({Offset at, double angle})? place(
      Offset target, Rect visible, Rect area) {
    if (area.isEmpty || visible.contains(target)) return null;
    final way = target - area.center;
    if (way == Offset.zero) return null;
    // Out of view but nearer than the edge of the area: right over it.
    final share = math.min(
      1.0,
      math.min(
        way.dx == 0 ? double.infinity : area.width / 2 / way.dx.abs(),
        way.dy == 0 ? double.infinity : area.height / 2 / way.dy.abs(),
      ),
    );
    return (at: area.center + way * share, angle: way.direction);
  }
}

class _TipPainter extends CustomPainter {
  const _TipPainter();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
        Path()
          ..lineTo(size.width, size.height / 2)
          ..lineTo(0, size.height)
          ..close(),
        Paint()..color = Kit2Colors.title,
      );

  @override
  bool shouldRepaint(_TipPainter old) => false;
}
