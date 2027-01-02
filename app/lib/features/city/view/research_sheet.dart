import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/city_destination.dart';
import '../data/guide_step.dart';
import 'cancel_timer.dart';
import 'guide_spotlight.dart';
import 'requirement_line.dart';
import 'smart_speedup.dart';

const _branches = ['economy', 'city', 'military', 'defense', 'siege'];

IconData _branchIcon(String branch) => switch (branch) {
      'economy' => Icons.agriculture,
      'city' => Icons.account_balance,
      'military' => Icons.military_tech,
      'defense' => Icons.security,
      'siege' => Icons.precision_manufacturing,
      _ => Icons.auto_stories,
    };

Color _branchAccent(String branch) => switch (branch) {
      'economy' => const Color(0xFF4E9A57),
      'city' => const Color(0xFF3E7CB1),
      'military' => const Color(0xFFB54135),
      'defense' => const Color(0xFF7B5EA7),
      'siege' => const Color(0xFFC87D2F),
      _ => const Color(0xFFD9A441),
    };

IconData _techIcon(String key) => switch (key) {
      'agriculture' => Icons.grass,
      'forestry' => Icons.forest,
      'storage' => Icons.warehouse,
      'masonry' => Icons.landscape,
      'commerce' => Icons.storefront,
      'architecture' => Icons.architecture,
      'scholarship' => Icons.menu_book,
      'logistics' => Icons.local_shipping,
      'medicine' => Icons.healing,
      'infantry_tactics' => Icons.shield,
      'archery_drills' => Icons.gps_fixed,
      'cavalry_charge' => Icons.bolt,
      'war_command' => Icons.workspace_premium,
      'fortification' => Icons.castle,
      'iron_shields' => Icons.verified_user,
      'siege_engineering' => Icons.precision_manufacturing,
      'reinforced_frames' => Icons.construction,
      'counterweight_arms' => Icons.bolt,
      'siege_logistics' => Icons.local_shipping,
      'field_hospitals' => Icons.local_hospital,
      _ => Icons.science,
    };

/// Opens the House of Wisdom full visual Research Tree screen.
Future<void> showResearchSheet(BuildContext context) {
  final cubit = context.read<CityCubit>()..clearActionError();

  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const ResearchTreeScreen(),
      ),
    ),
  );
}

class ResearchTreeScreen extends StatefulWidget {
  const ResearchTreeScreen({super.key});

  @override
  State<ResearchTreeScreen> createState() => _ResearchTreeScreenState();
}

class _ResearchTreeScreenState extends State<ResearchTreeScreen> {
  String _branch = 'economy';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final accent = _branchAccent(_branch);

    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        if (city == null) {
          return const Scaffold(
            backgroundColor: Kit2Colors.bottom,
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final research = city.research;
        final techs = research.techsInBranch(_branch);
        final activeAction =
            research.actions.isEmpty ? null : research.actions.first;
        final guidedTech =
            activeAction == null && GuideStep.waitsAt(city, 'research')
                ? _firstStartable(techs, research.houseLevel, state)
                : null;

        final completedInBranch =
            techs.where((t) => t.level > 0).fold<int>(0, (sum, t) => sum + t.level);
        final maxInBranch =
            techs.fold<int>(0, (sum, t) => sum + t.maxLevel);
        final branchPct = maxInBranch <= 0
            ? 0
            : ((completedInBranch / maxInBranch) * 100).round();
        final interior = GameArt.buildingInterior('house_of_wisdom');

        return Kit2Screen(
          title: s.building('house_of_wisdom'),
          trailing: Kit2GoldBalance(gold: city.gold),
          body: Stack(
            children: [
              if (interior != null)
                Positioned.fill(
                  child: GameAssetImage(
                    assetPath: interior,
                    fit: BoxFit.cover,
                    decodeWidth: MediaQuery.sizeOf(context).width,
                    fallback: const SizedBox.shrink(),
                  ),
                ),
              Positioned.fill(
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.62)),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 12, 6),
                    child: _BranchBar(
                      current: _branch,
                      onChanged: (b) {
                        context.read<CityCubit>().clearActionError();
                        setState(() => _branch = b);
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${s.level} ${research.houseLevel}',
                          style: const TextStyle(
                            color: AppTheme.sand,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xCC0A1220),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: Kit2Colors.line.withValues(alpha: 0.7)),
                          ),
                          child: Text(
                            '$branchPct%',
                            style: const TextStyle(
                              color: Kit2Colors.title,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (activeAction != null)
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 10),
                      child: _ActiveResearchBanner(
                        action: activeAction,
                        state: state,
                      ),
                    ),
                  Expanded(
                    child: research.houseLevel < 1
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: _LockedNotice(text: s.needsHouse(1)),
                            ),
                          )
                        : _VisualTechTree(
                            techs: techs,
                            houseLevel: research.houseLevel,
                            activeTechKey: activeAction?.techKey,
                            guidedTechKey: guidedTech,
                            accent: accent,
                            onSelectTech: (tech) =>
                                _openTechModal(context, tech.key),
                          ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The first research the guide can send the player to.
String? _firstStartable(
        List<ResearchTech> techs, int houseLevel, CityState state) =>
    techs
        .where((t) => switch (t.next) {
              final next? => next.requiresHouse <= houseLevel &&
                  next.missingPrereqs.isEmpty &&
                  state.canAfford(next.cost),
              null => false,
            })
        .firstOrNull
        ?.key;

// ---------------------------------------------------------------- Branch Bar

class _BranchBar extends StatelessWidget {
  const _BranchBar({required this.current, required this.onChanged});

  final String current;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return Row(
      children: [
        for (final b in _branches)
          Expanded(
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 3),
              child: GestureDetector(
                onTap: () => onChanged(b),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    gradient: current == b
                        ? const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFF33496F), Color(0xFF1F2F4E)],
                          )
                        : const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFF0D1626), Color(0xFF0A111D)],
                          ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: current == b
                          ? Kit2Colors.line
                          : const Color(0x33D9A441),
                      width: current == b ? 1.4 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GameAssetImage(
                        assetPath: GameArt.researchBranch(b),
                        width: 24,
                        height: 24,
                        fallback: Icon(
                          _branchIcon(b),
                          size: 18,
                          color: current == b
                              ? Kit2Colors.title
                              : const Color(0xFFCBB88B),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            s.branch(b),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: current == b
                                  ? Kit2Colors.title
                                  : AppTheme.sand,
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
      ],
    );
  }
}

// ---------------------------------------------------------------- Visual Tech Tree Canvas

class _VisualTechTree extends StatelessWidget {
  const _VisualTechTree({
    required this.techs,
    required this.houseLevel,
    required this.activeTechKey,
    required this.guidedTechKey,
    required this.accent,
    required this.onSelectTech,
  });

  final List<ResearchTech> techs;
  final int houseLevel;
  final String? activeTechKey;
  final String? guidedTechKey;
  final Color accent;
  final ValueChanged<ResearchTech> onSelectTech;

  static const double _rowHeight = 176;
  static const double _topPad = 48;
  static const double _bottomPad = 60;
  static const double _nodeWidth = 140;
  static const double _nodeHeight = 144;

  @override
  Widget build(BuildContext context) {
    if (techs.isEmpty) return const SizedBox.shrink();

    final maxY = techs.fold<int>(0, (m, t) => math.max(m, t.y));
    final rows = <int, List<ResearchTech>>{};
    for (final t in techs) {
      rows.putIfAbsent(t.y, () => []).add(t);
    }
    for (final list in rows.values) {
      list.sort((a, b) => a.x.compareTo(b.x));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final canvasWidth = math.max(constraints.maxWidth, 340.0);
        final canvasHeight = _topPad + (maxY + 1) * _rowHeight + _bottomPad;

        // Compute center Offset of each medallion node.
        final centers = <String, Offset>{};
        final techMap = <String, ResearchTech>{};

        for (final entry in rows.entries) {
          final y = entry.key;
          final rowTechs = entry.value;
          final count = rowTechs.length;
          final centerY = _topPad + y * _rowHeight + 44;

          for (var i = 0; i < count; i++) {
            final tech = rowTechs[i];
            final centerX = canvasWidth * (2 * i + 1) / (2 * count);
            centers[tech.key] = Offset(centerX, centerY);
            techMap[tech.key] = tech;
          }
        }

        // Build connector edges from prerequisites.
        final edges = <_TreeEdge>[];
        for (final tech in techs) {
          final to = centers[tech.key];
          if (to == null) continue;
          for (final req in tech.requires.entries) {
            final from = centers[req.key];
            final parent = techMap[req.key];
            if (from == null || parent == null) continue;
            edges.add(_TreeEdge(
              from: from,
              to: to,
              unlocked: parent.level >= req.value,
            ));
          }
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: SizedBox(
            width: canvasWidth,
            height: canvasHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _TreeBackdropPainter(
                      edges: edges,
                      accent: accent,
                    ),
                  ),
                ),
                for (final tech in techs)
                  if (centers[tech.key] != null)
                    Positioned(
                      left: centers[tech.key]!.dx - _nodeWidth / 2,
                      top: centers[tech.key]!.dy - 44,
                      width: _nodeWidth,
                      height: _nodeHeight,
                      child: GuideSpotlight(
                        active: tech.key == guidedTechKey,
                        child: _TechMedallionNode(
                          tech: tech,
                          houseLevel: houseLevel,
                          isResearching: tech.key == activeTechKey,
                          accent: accent,
                          onTap: () => onSelectTech(tech),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TreeEdge {
  const _TreeEdge({
    required this.from,
    required this.to,
    required this.unlocked,
  });

  final Offset from;
  final Offset to;
  final bool unlocked;
}

class _TreeBackdropPainter extends CustomPainter {
  const _TreeBackdropPainter({required this.edges, required this.accent});

  final List<_TreeEdge> edges;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle diamond geometric grid in the background.
    final bgPaint = Paint()
      ..color = const Color(0x0BD9A441)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    const step = 64.0;
    for (double y = 0; y < size.height + step; y += step) {
      for (double x = 0; x < size.width + step; x += step) {
        final path = Path()
          ..moveTo(x, y - 16)
          ..lineTo(x + 16, y)
          ..lineTo(x, y + 16)
          ..lineTo(x - 16, y)
          ..close();
        canvas.drawPath(path, bgPaint);
      }
    }

    // Draw connector pipes between prerequisite nodes and children.
    for (final edge in edges) {
      final start = Offset(edge.from.dx, edge.from.dy + 34);
      final end = Offset(edge.to.dx, edge.to.dy - 36);
      final midY = (start.dy + end.dy) / 2;

      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(
          start.dx,
          midY,
          end.dx,
          midY,
          end.dx,
          end.dy,
        );

      if (edge.unlocked) {
        // Outer golden glow
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0x44F3CF7A)
            ..strokeWidth = 8
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round,
        );
        // Inner bright gold pipe
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFFF3CF7A)
            ..strokeWidth = 3
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round,
        );
      } else {
        // Locked muted steel/bronze connector
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0x6636495E)
            ..strokeWidth = 3.5
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round,
        );
      }

      // Small jewel dot at the child entry point.
      canvas.drawCircle(
        end,
        4,
        Paint()
          ..color =
              edge.unlocked ? const Color(0xFFFFE7A3) : const Color(0xFF475C73),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TreeBackdropPainter oldDelegate) =>
      oldDelegate.edges != edges || oldDelegate.accent != accent;
}

class _TechMedallionNode extends StatelessWidget {
  const _TechMedallionNode({
    required this.tech,
    required this.houseLevel,
    required this.isResearching,
    required this.accent,
    required this.onTap,
  });

  final ResearchTech tech;
  final int houseLevel;
  final bool isResearching;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final next = tech.next;
    final maxed = next == null;
    final locked = next != null &&
        (houseLevel < next.requiresHouse || next.missingPrereqs.isNotEmpty);

    final effectEntry = tech.effects.entries.firstOrNull;
    final currentPct = effectEntry == null
        ? 0
        : (effectEntry.value * tech.level * 100).round();

    final ringColors = isResearching
        ? const [Color(0xFF9BE1FF), Color(0xFF3E9CE0), Color(0xFF1A4F7A)]
        : maxed
            ? const [Color(0xFFFFF0B8), Color(0xFFE0A93B), Color(0xFF8C5B0C)]
            : locked
                ? const [
                    Color(0xFF566778),
                    Color(0xFF344252),
                    Color(0xFF1B2530)
                  ]
                : const [
                    Color(0xFFF6D98B),
                    Color(0xFFC68E2D),
                    Color(0xFF6B460E)
                  ];

    final coreColor = locked
        ? const Color(0xFF1B2734)
        : isResearching
            ? const Color(0xFF1E4970)
            : Color.lerp(const Color(0xFF15283C), accent, 0.45)!;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              // Outer ornate medallion ring
              Container(
                key: maxed ? ValueKey('tech_completed_${tech.key}') : null,
                width: 78,
                height: 78,
                padding: EdgeInsets.all(maxed ? 4.0 : 3.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: ringColors,
                  ),
                  boxShadow: [
                    const BoxShadow(
                      color: Color(0xAA000000),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                    if (isResearching)
                      const BoxShadow(
                        color: Color(0x885DA9E9),
                        blurRadius: 16,
                      )
                    else if (maxed) ...const [
                      BoxShadow(
                        color: Color(0xAAFFD75E),
                        blurRadius: 16,
                        spreadRadius: 1.5,
                      ),
                      BoxShadow(
                        color: Color(0x7758C96B),
                        blurRadius: 22,
                      ),
                    ] else if (tech.level > 0)
                      const BoxShadow(
                        color: Color(0x55D9A441),
                        blurRadius: 8,
                      ),
                  ],
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(-0.25, -0.3),
                      radius: 0.9,
                      colors: [
                        Color.lerp(coreColor, Colors.white, 0.16)!,
                        coreColor,
                        Color.lerp(coreColor, Colors.black, 0.4)!,
                      ],
                    ),
                    border:
                        Border.all(color: const Color(0x66000000), width: 1.2),
                  ),
                  child: ClipOval(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: GameAssetImage(
                        assetPath: GameArt.researchTech(tech.key),
                        fit: BoxFit.contain,
                        fallback: Icon(
                          _techIcon(tech.key),
                          size: 32,
                          color: locked
                              ? const Color(0xFF7B8B9C)
                              : isResearching
                                  ? const Color(0xFFBCEBFF)
                                  : const Color(0xFFFFF2CC),
                          shadows: const [
                            Shadow(
                              color: Color(0xAA000000),
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Lock badge top-end
              if (locked)
                PositionedDirectional(
                  top: -2,
                  end: -2,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF15202B),
                      border: Border.all(color: const Color(0xFF6B7C8E)),
                    ),
                    child: const Icon(Icons.lock,
                        size: 12, color: Color(0xFFB5C2CF)),
                  ),
                ),
              // Completed checkmark badge top-end
              if (maxed && !isResearching)
                PositionedDirectional(
                  top: -2,
                  end: -2,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF2F7D3B),
                      border: Border.all(color: const Color(0xFFFFF0B8), width: 1.2),
                    ),
                    child: const Icon(Icons.check,
                        size: 12, color: Colors.white),
                  ),
                ),
              // Active researching badge top-end
              if (isResearching)
                PositionedDirectional(
                  top: -2,
                  end: -2,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF1C649E),
                      border: Border.all(color: const Color(0xFFBCEBFF)),
                    ),
                    child: const Icon(Icons.hourglass_top,
                        size: 12, color: Colors.white),
                  ),
                ),
              // Level pill overlapping bottom edge
              Positioned(
                bottom: -8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: maxed
                          ? const [Color(0xFF56AD5E), Color(0xFF2F6F36)]
                          : tech.level > 0
                              ? const [Color(0xFFE9BA58), Color(0xFFA86F16)]
                              : const [Color(0xFF1C2C3E), Color(0xFF0E1824)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: maxed || tech.level > 0
                          ? const Color(0xFFFFF0C4)
                          : const Color(0x77D9A441),
                      width: 1,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Color(0x88000000), blurRadius: 4),
                    ],
                  ),
                  child: Text(
                    '${tech.level}/${tech.maxLevel}',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: tech.level > 0 && !maxed
                          ? const Color(0xFF1F1403)
                          : Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          _TechNamePlate(name: s.tech(tech.key), locked: locked),
          if (currentPct > 0)
            Container(
              margin: const EdgeInsets.only(top: 2),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xE00A1220),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0x558FCB92),
                  width: 0.7,
                ),
              ),
              child: Text(
                AppStrings.ltr('+$currentPct%'),
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF8FCB92),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The technology's name on a slim kit bar under its medallion.
class _TechNamePlate extends StatelessWidget {
  const _TechNamePlate({required this.name, required this.locked});

  final String name;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: KitSliceImage(
              slice: KitSlice.resourceBar,
              fallback: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xCC0B141E),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x55D9A441)),
                ),
              ),
            ),
          ),
          Padding(
            // Keeps the name clear of the bar's end caps.
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                name,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: locked ? const Color(0xFFB9AD97) : AppTheme.ivory,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Active Research Banner

class _ActiveResearchBanner extends StatelessWidget {
  const _ActiveResearchBanner({required this.action, required this.state});

  final ResearchAction action;
  final CityState state;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final cubit = context.read<CityCubit>();
    final now = state.now ?? DateTime.now().toUtc();
    final left = action.leftAt(now);
    final price = city.rules.speedupPrice(left);
    final starterLeft = city.starterSpeedupsFor(left);

    return Container(
      padding: const EdgeInsetsDirectional.all(14),
      decoration: BoxDecoration(
        color: const Color(0xEB102238),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x995DA9E9), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1C466B),
                  border: Border.all(color: const Color(0xFF9BE1FF)),
                ),
                child: Icon(_techIcon(action.techKey),
                    size: 20, color: const Color(0xFFBCEBFF)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tech(action.techKey),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: AppTheme.ivory,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${s.level} ${action.toLevel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: AppTheme.sand,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          s.formatClock(left),
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                            color: Color(0xFF9BE1FF),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: action.progressAt(now),
                        minHeight: 7,
                        backgroundColor: const Color(0xFF09131F),
                        color: const Color(0xFF5DA9E9),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              GameButton(
                label: price == 0 ? s.finishFree : s.exactAmount(price),
                leading: price == 0 ? null : const CurrencyIcon.gold(size: 16),
                variant: price == 0
                    ? GameButtonVariant.green
                    : GameButtonVariant.gold,
                height: 36,
                onTap: state.busy || city.gold < price
                    ? null
                    : () async {
                        final sure = price == 0 ||
                            await confirmGoldSpend(
                              context,
                              what: s.fill('spend_gold_finish',
                                  '${s.tech(action.techKey)} ${s.level} ${action.toLevel}'),
                              price: price,
                              balance: city.gold,
                            );
                        if (sure) {
                          await cubit.speedupResearch(action,
                              withGold: price > 0);
                        }
                      },
              ),
            ],
          ),
          if (starterLeft > 0) ...[
            const SizedBox(height: 10),
            GameButton(
              label: s.beginnerSpeedup(starterLeft),
              icon: Icons.bolt,
              variant: GameButtonVariant.green,
              height: 42,
              onTap: state.busy
                  ? null
                  : () => cubit.speedupResearch(action,
                      withGold: false, beginnerFree: true),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GameButton(
                  key: const ValueKey('smart_speedup_button'),
                  label: s.smartSpeedup,
                  icon: Icons.auto_awesome,
                  height: 38,
                  onTap: state.busy
                      ? null
                      : () =>
                          showSmartSpeedupDialog(context, actionId: action.id),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GameButton(
                  key: const ValueKey('cancel_timer_button'),
                  label: s.cancelTimerButton,
                  variant: GameButtonVariant.red,
                  height: 38,
                  onTap: state.busy
                      ? null
                      : () async {
                          final sure = await confirmCancelTimer(
                            context,
                            refundLines: [s.cancelRefundFull],
                          );
                          if (!sure) return;
                          final res = await cubit.cancelResearch(action.id);
                          if (!context.mounted) return;
                          final lines = refundLinesFrom(
                              s, (res['refunded'] as Map?) ?? const {});
                          if (lines.isNotEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(lines.join(' '))));
                          }
                        },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Tech Detail Modal

void _openTechModal(BuildContext context, String techKey) {
  final cubit = context.read<CityCubit>()..clearActionError();

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: _TechDetailModal(techKey: techKey),
    ),
  );
}

class _TechDetailModal extends StatelessWidget {
  const _TechDetailModal({required this.techKey});

  final String techKey;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        if (city == null) return const SizedBox(height: 120);

        final research = city.research;
        ResearchTech? tech;
        for (final t in research.techs) {
          if (t.key == techKey) {
            tech = t;
            break;
          }
        }
        if (tech == null) return const SizedBox(height: 120);

        final next = tech.next;
        final cubit = context.read<CityCubit>();
        final accent = _branchAccent(tech.branch);

        final effectLines = tech.effects.entries.map((e) {
          final curr = (e.value * tech!.level * 100).round();
          final nextVal =
              next == null ? null : (e.value * next.level * 100).round();
          return nextVal == null
              ? '${s.stat(e.key)}: ${AppStrings.ltr('+$curr%')}'
              : '${s.stat(e.key)}: ${AppStrings.ltr('+$curr%')} ${s.arrow} ${AppStrings.ltr('+$nextVal%')}';
        }).toList();

        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFA17283B), Color(0xFC0B141E)],
            ),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(color: Color(0xCCD9A441), width: 1.8),
            ),
            boxShadow: [
              BoxShadow(
                color: Color(0xCC000000),
                blurRadius: 20,
                offset: Offset(0, -4),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: const Color(0x99D9A441),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [
                              Color(0xFFF6D98B),
                              Color(0xFFC68E2D),
                              Color(0xFF754E10),
                            ],
                          ),
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color.lerp(
                                const Color(0xFF142436), accent, 0.45),
                          ),
                          child: Icon(_techIcon(tech.key),
                              size: 32, color: const Color(0xFFFFF2CC)),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.tech(tech.key),
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFF3CF7A),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${s.level} ${tech.level} / ${tech.maxLevel}',
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            for (final line in effectLines)
                              Text(
                                line,
                                style: const TextStyle(
                                  color: Color(0xFF8FCB92),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (next == null)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E1A28),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0x6656AD5E)),
                      ),
                      child: Text(
                        s.researchMax,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF8FCB92),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  else ...[
                    _CostChips(cost: next.cost, state: state),
                    const SizedBox(height: 12),
                    _MetaRow(
                      icon: Icons.schedule,
                      label: s.duration,
                      value: s.clockChange(next.baseSeconds ?? 0, next.seconds),
                    ),
                    _MetaRow(
                      icon: Icons.shield,
                      label: s.powerGain,
                      value: AppStrings.ltr('+${s.compactAmount(next.powerGain)}'),
                    ),
                    if (research.houseLevel < next.requiresHouse)
                      RequirementLine(
                        text: s.needsHouse(next.requiresHouse),
                        to: const CityDestination.building('house_of_wisdom'),
                      ),
                    for (final e in next.missingPrereqs.entries)
                      RequirementLine(
                        text:
                            '${s.requiresTech}: ${s.tech(e.key)} ${s.level} ${e.value}',
                        onGo: () => _openTechModal(context, e.key),
                      ),
                    if (research.busy)
                      RequirementLine(
                        icon: Icons.hourglass_bottom,
                        text: s.researchBusy,
                      ),
                    if (!state.canAfford(next.cost))
                      MissingResources(cost: next.cost, state: state),
                    const SizedBox(height: 16),
                    Builder(
                      builder: (context) {
                        final enabled = !research.busy &&
                            research.houseLevel >= next.requiresHouse &&
                            next.missingPrereqs.isEmpty &&
                            state.canAfford(next.cost) &&
                            !state.busy;

                        return GuideSpotlight(
                          active:
                              enabled && GuideStep.waitsAt(city, 'research'),
                          circular: false,
                          child: GameButton(
                            label: s.startResearch,
                            icon: Icons.science,
                            height: 48,
                            busy: state.busy,
                            onTap: enabled
                                ? () async {
                                    await cubit.startResearch(tech!.key);
                                    if (context.mounted &&
                                        cubit.state.actionError == null) {
                                      Navigator.of(context).pop();
                                    }
                                  }
                                : null,
                          ),
                        );
                      },
                    ),
                  ],
                  if (state.actionError != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsetsDirectional.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0x33D9534F),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        s.error(
                          state.actionError!.code,
                          network: state.actionError!.isNetwork,
                        ),
                        style: const TextStyle(color: Color(0xFFFF9A90)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- Shared small widgets

class _CostChips extends StatelessWidget {
  const _CostChips({required this.cost, required this.state});

  final Map<String, int> cost;
  final CityState state;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final items = cost.entries.where((e) => e.value > 0).toList();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          Builder(
            builder: (context) {
              final enough = state.amountOfType(item.key) >= item.value;
              return Container(
                padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.ink,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: enough ? AppTheme.line : const Color(0xFFD9534F),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ResourceIcon(item.key),
                    const SizedBox(width: 6),
                    Text(
                      s.compactAmount(item.value,
                          rounding: CompactRounding.ceil),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color:
                            enough ? AppTheme.ivory : const Color(0xFFFF7A70),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppTheme.sand),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label, style: const TextStyle(color: AppTheme.sand)),
          ),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppTheme.ivory,
            ),
          ),
        ],
      ),
    );
  }
}

class _LockedNotice extends StatelessWidget {
  const _LockedNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1A28),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x55D9A441)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_outline, size: 40, color: AppTheme.sand),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.sand, fontSize: 15),
          ),
          const SizedBox(height: 12),
          const GoButton(to: CityDestination.building('house_of_wisdom')),
        ],
      ),
    );
  }
}
