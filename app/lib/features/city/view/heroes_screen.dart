import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import 'hero_books_sheet.dart';
import '../data/city.dart';
import '../data/city_destination.dart';
import '../data/guide_step.dart';
import 'guide_spotlight.dart';
import 'requirement_line.dart';

enum HeroesTab { roster, recruit }

Color _rarityColor(String rarity) => switch (rarity) {
      'legendary' => const Color(0xFFE9A825),
      'rare' => const Color(0xFF7C56D9),
      _ => const Color(0xFF3E8B5B),
    };

List<Color> _rarityFrame(String rarity) => switch (rarity) {
      'legendary' => const [
          Color(0xFFFFF0B8),
          Color(0xFFE0A42B),
          Color(0xFF8C5609),
        ],
      'rare' => const [
          Color(0xFFD5C2FF),
          Color(0xFF8054E0),
          Color(0xFF3B217A),
        ],
      _ => const [
          Color(0xFFA9E4BA),
          Color(0xFF43955E),
          Color(0xFF1E4C2D),
        ],
    };

IconData _heroEmblem(String specialty) => switch (specialty) {
      'infantry_attack' || 'infantry_defense' => Icons.shield,
      'cavalry_attack' || 'cavalry_defense' => Icons.bolt,
      'archer_attack' || 'archer_defense' => Icons.gps_fixed,
      'siege_attack' || 'siege_defense' => Icons.precision_manufacturing,
      'all_command' => Icons.workspace_premium,
      'defense' => Icons.security,
      'training' => Icons.military_tech,
      'building' => Icons.architecture,
      'research' => Icons.menu_book,
      'economy' => Icons.music_note,
      'gathering' => Icons.local_shipping,
      _ => Icons.person,
    };

int _rarityRank(String rarity) => switch (rarity) {
      'legendary' => 3,
      'rare' => 2,
      _ => 1,
    };

/// Circular hero portrait framed from the top (`Alignment.topCenter` + `BoxFit.cover`)
/// so vertical 3:4 (`768×1024`) transparent WebP portraits show the hero's face cleanly.
/// Falls back to legacy `.png`, then to troop-type icon + hero name when missing.
class HeroPortrait extends StatelessWidget {
  const HeroPortrait({
    super.key,
    required this.heroKey,
    required this.heroName,
    required this.rarity,
    required this.specialty,
    this.size = 86,
  });

  final String heroKey;
  final String heroName;
  final String rarity;
  final String specialty;
  final double size;

  Widget _iconFallback(Color color) => DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.lerp(const Color(0xFF121E2C), color, 0.38),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _heroEmblem(specialty),
                size: size * 0.34,
                color: const Color(0xFFFFF4D2),
              ),
              const SizedBox(height: 2),
              Text(
                heroName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: (size * 0.11).clamp(8.0, 11.0),
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                  color: const Color(0xFFFFF4D2),
                ),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final color = _rarityColor(rarity);

    return RarityFrame.circle(
      rarity: rarity,
      size: size,
      child: Image.asset(
        GameArt.hero(heroKey),
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        cacheWidth: (size * 2).round().clamp(64, 512),
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => _iconFallback(color),
      ),
    );
  }
}

/// Full vertical 3:4 (`768×1024`) hero portrait for the Hero Detail sheet.
class HeroFullPortrait extends StatelessWidget {
  const HeroFullPortrait({
    super.key,
    required this.heroKey,
    required this.heroName,
    required this.rarity,
    required this.specialty,
    this.width = 96,
    this.height = 128,
  });

  final String heroKey;
  final String heroName;
  final String rarity;
  final String specialty;
  final double width;
  final double height;

  Widget _iconFallback(Color color) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: Color.lerp(const Color(0xFF121E2C), color, 0.35),
        ),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _heroEmblem(specialty),
                size: width * 0.42,
                color: const Color(0xFFFFF4D2),
              ),
              const SizedBox(height: 6),
              Text(
                heroName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                  color: Color(0xFFFFF4D2),
                ),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final color = _rarityColor(rarity);

    return RarityFrame.card(
      rarity: rarity,
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(const Color(0xFF162538), color, 0.28)!,
              const Color(0xFF0A121C),
            ],
          ),
        ),
        child: Image.asset(
          GameArt.hero(heroKey),
          fit: BoxFit.contain,
          alignment: Alignment.bottomCenter,
          cacheWidth: (width * 2).round().clamp(64, 512),
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => _iconFallback(color),
        ),
      ),
    );
  }
}

/// Opens the full-screen Andalusian Hero Hall (Roster + Recruit).
Future<void> showHeroesScreen(
  BuildContext context, {
  HeroesTab? initialTab,
}) {
  final cubit = context.read<CityCubit>()..clearActionError();
  // The guide's first summon happens on the other tab.
  final tab = initialTab ??
      (GuideStep.waitsAt(cubit.state.city, 'heroes')
          ? HeroesTab.recruit
          : HeroesTab.roster);

  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: HeroesScreen(initialTab: tab),
      ),
    ),
  );
}

/// A hero standing on a background: the sides and the bottom of the picture fade out, so
/// the place where it was cut does not show.
class SoftEdgeHero extends StatelessWidget {
  const SoftEdgeHero({
    super.key,
    required this.heroKey,
    required this.decodeWidth,
    required this.fallback,
  });

  final String heroKey;
  final double decodeWidth;
  final Widget fallback;

  static const _sides = LinearGradient(
    colors: [
      Colors.transparent,
      Colors.black,
      Colors.black,
      Colors.transparent,
    ],
    stops: [0, .16, .84, 1],
  );
  static const _bottom = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Colors.black, Colors.black, Colors.transparent],
    stops: [0, .72, 1],
  );

  @override
  Widget build(BuildContext context) => AspectRatio(
        // The shape of the pictures, so the fade starts at their own edges.
        aspectRatio: 3 / 4,
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: _bottom.createShader,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: _sides.createShader,
            child: GameAssetImage(
              assetPath: GameArt.hero(heroKey),
              fit: BoxFit.contain,
              alignment: Alignment.bottomCenter,
              decodeWidth: decodeWidth,
              fallback: fallback,
            ),
          ),
        ),
      );
}

class HeroesScreen extends StatefulWidget {
  const HeroesScreen({super.key, this.initialTab = HeroesTab.roster});

  final HeroesTab initialTab;

  @override
  State<HeroesScreen> createState() => _HeroesScreenState();
}

class _HeroesScreenState extends State<HeroesScreen> {
  late HeroesTab _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        if (city == null) {
          return Kit2Screen(
            title: s.building('hero_hall'),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final heroes = city.heroes;

        return Kit2Screen(
          title: s.building('hero_hall'),
          trailing: _SealsPill(count: heroes.recruit.summonSeals),
          tabs: Kit2Tabs<HeroesTab>(
            current: _tab,
            items: [
              (value: HeroesTab.roster, label: s.heroesTab, count: 0),
              (value: HeroesTab.recruit, label: s.recruitTab, count: 0),
            ],
            onChanged: (t) {
              context.read<CityCubit>().clearActionError();
              setState(() => _tab = t);
            },
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.actionError != null)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 2),
                  child: Container(
                    padding: const EdgeInsetsDirectional.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0x33D9534F),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0x99D9534F)),
                    ),
                    child: Text(
                      s.error(
                        state.actionError!.code,
                        network: state.actionError!.isNetwork,
                      ),
                      style: const TextStyle(color: Color(0xFFFF9A90)),
                    ),
                  ),
                ),
              Expanded(
                child: _tab == HeroesTab.roster
                    ? _RosterView(
                        heroes: heroes,
                        onTapHero: (h) => _openHeroDetail(context, h.key),
                      )
                    : _RecruitView(
                        state: state,
                        city: city,
                        onPullResult: (result) =>
                            _showPullReveal(context, result),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openHeroDetail(BuildContext context, String heroKey) {
    final cubit = context.read<CityCubit>()..clearActionError();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: HeroDetailScreen(heroKey: heroKey),
        ),
      ),
    );
  }

  void _showPullReveal(BuildContext context, HeroPullResult result) {
    showHeroPullReveal(context, result);
  }
}

/// Full-screen hero summon reveal styled after the unified "congratulations"
/// reward dialog (UI-3 #12).
Future<void> showHeroPullReveal(BuildContext context, HeroPullResult result) {
  GameAudio.instance.playSfx(
    result.rarity == 'legendary' ? GameSfx.victory : GameSfx.claimResource,
  );
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0xE6060A12),
    transitionDuration: GameAudio.instance.reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 220),
    transitionBuilder: (_, animation, __, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (_, __, ___) => _HeroPullRevealWindow(result: result),
  );
}

class _HeroPullRevealWindow extends StatelessWidget {
  const _HeroPullRevealWindow({required this.result});

  final HeroPullResult result;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final frame = _rarityFrame(result.rarity);
    final color = _rarityColor(result.rarity);
    final screen = MediaQuery.sizeOf(context);

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          GameAssetImage(
            assetPath: GameArt.summonBackground,
            fit: BoxFit.cover,
            decodeWidth: screen.width,
            fallback: const ColoredBox(color: Color(0xFF0A1220)),
          ),
          const ColoredBox(color: Color(0xA6080C14)),
          const GoldSparksBurst(),
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: OverflowBox(
                                maxWidth: 440,
                                maxHeight: 440,
                                child: Opacity(
                                  opacity: 0.55,
                                  child: GameAssetImage(
                                    assetPath: GameArt.kit2('victory_glow'),
                                    decodeWidth: 440,
                                    fallback: const SizedBox.shrink(),
                                  ),
                                ),
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                GameTitleRibbon(
                                  title: result.isDuplicate
                                      ? s.duplicateHeroTitle
                                      : s.newHeroTitle,
                                  height: 88,
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  width: 176,
                                  height: 220,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                        color: frame.first, width: 2),
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        color.withValues(alpha: 0.35),
                                        const Color(0xDD0A1220),
                                      ],
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: color.withValues(alpha: 0.55),
                                        blurRadius: 24,
                                      ),
                                    ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: GameAssetImage(
                                      assetPath: GameArt.hero(result.heroKey),
                                      fit: BoxFit.contain,
                                      alignment: Alignment.bottomCenter,
                                      decodeWidth: 260,
                                      fallback: HeroPortrait(
                                        heroKey: result.heroKey,
                                        heroName: s.hero(result.heroKey),
                                        rarity: result.rarity,
                                        specialty: 'all_command',
                                        size: 96,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  s.hero(result.heroKey),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: AppTheme.ivory,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.28),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: frame.first),
                                  ),
                                  child: Text(
                                    s.rarity(result.rarity),
                                    style: TextStyle(
                                      color: frame.first,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                if (result.isDuplicate) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xCC122818),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                          color: Kit2Colors.mine, width: 1.2),
                                    ),
                                    child: Text(
                                      s.shardsGained(result.shardsGained),
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w900,
                                        color: Kit2Colors.mine,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  child: SizedBox(
                    width: 200,
                    child: GameButton(
                      label: s.ok,
                      variant: GameButtonVariant.green,
                      height: 50,
                      onTap: () {
                        GameAudio.instance.playSfx(GameSfx.dialogClose);
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Header Pills

class _SealsPill extends StatelessWidget {
  const _SealsPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
        height: 28,
        constraints: const BoxConstraints(maxWidth: 88),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xF20A1220),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x99D9A441)),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              const GameAssetImage(
                assetPath: GameArt.summonSeal,
                width: 18,
                height: 18,
                decodeWidth: 24,
                fallback:
                    Icon(Icons.verified, size: 15, color: Color(0xFF63BD69)),
              ),
              const SizedBox(width: 4),
              Text(
                '$count',
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      );
}

class _DinarPill extends StatelessWidget {
  const _DinarPill({required this.amount});

  final num amount;

  @override
  Widget build(BuildContext context) => Container(
        height: 28,
        constraints: const BoxConstraints(maxWidth: 92),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xF20A1220),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x99D9A441)),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              const CurrencyIcon.dinar(size: 16),
              const SizedBox(width: 4),
              Text(
                AppStrings.of(context).compactAmount(amount),
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      );
}

// ---------------------------------------------------------------- Roster Grid

class _RosterView extends StatefulWidget {
  const _RosterView({required this.heroes, required this.onTapHero});

  final HeroesInfo heroes;
  final ValueChanged<HeroInfo> onTapHero;

  @override
  State<_RosterView> createState() => _RosterViewState();
}

class _RosterViewState extends State<_RosterView> {
  String _filter = 'all';

  /// How the roster is ordered. Rarity was the only order before; a player who is
  /// hunting a star-up or a level wants to see those first.
  String _sort = 'rarity';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final filters = <(String, String)>[
      ('all', s.get('all')),
      ('infantry', s.troop('infantry')),
      ('cavalry', s.troop('cavalry')),
      ('archer', s.troop('archer')),
      ('siege', s.get('hero_filter_siege')),
      ('city', s.get('hero_filter_city')),
    ];

    int sortHeroes(HeroInfo a, HeroInfo b) {
      if (_sort == 'level') {
        final byLevel = b.level.compareTo(a.level);
        if (byLevel != 0) return byLevel;
      } else if (_sort == 'stars') {
        final byStars = b.stars.compareTo(a.stars);
        if (byStars != 0) return byStars;
        final byLevel = b.level.compareTo(a.level);
        if (byLevel != 0) return byLevel;
      }
      final r = _rarityRank(b.rarity).compareTo(_rarityRank(a.rarity));
      if (r != 0) return r;
      if (a.recruited) return b.level.compareTo(a.level);
      final aRatio = a.recruitShards > 0 ? a.shards / a.recruitShards : 0.0;
      final bRatio = b.recruitShards > 0 ? b.shards / b.recruitShards : 0.0;
      return bRatio.compareTo(aRatio);
    }

    final matching = widget.heroes.roster.where((h) {
      if (_filter == 'all') return true;
      return h.troopType == _filter;
    }).toList();

    final owned = matching.where((h) => h.recruited).toList()..sort(sortHeroes);
    final locked = matching.where((h) => !h.recruited).toList()
      ..sort(sortHeroes);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Row(
            children: [
              for (final (key, label) in filters)
                Expanded(
                  child: _FilterChip(
                    label: label,
                    selected: _filter == key,
                    onTap: () => setState(() => _filter = key),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: Row(
            children: [
              const Padding(
                padding: EdgeInsetsDirectional.only(end: 6),
                child: Icon(Icons.sort, size: 15, color: AppTheme.sand),
              ),
              for (final (key, label) in <(String, String)>[
                ('rarity', s.sortByRarity),
                ('level', s.sortByLevel),
                ('stars', s.sortByStars),
              ])
                Expanded(
                  child: _FilterChip(
                    label: label,
                    selected: _sort == key,
                    onTap: () => setState(() => _sort = key),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
            children: [
              if (owned.isNotEmpty)
                TileGrid(
                  columns: 4,
                  gap: 8,
                  children: [
                    for (final h in owned)
                      HeroTile(
                        heroKey: h.key,
                        name: s.hero(h.key),
                        rarity: h.rarity,
                        level: h.level,
                        stars: h.stars,
                        owned: true,
                        onTap: () => widget.onTapHero(h),
                      ),
                  ],
                ),
              if (locked.isNotEmpty) ...[
                if (owned.isNotEmpty) const SizedBox(height: 8),
                Kit2Section(s.unrecruitedHeroes),
                const SizedBox(height: 4),
                TileGrid(
                  columns: 4,
                  gap: 8,
                  children: [
                    for (final h in locked)
                      HeroTile(
                        heroKey: h.key,
                        name: s.hero(h.key),
                        rarity: h.rarity,
                        owned: false,
                        shardProgress: h.recruitShards > 0
                            ? h.shards / h.recruitShards
                            : 0,
                        onTap: () => widget.onTapHero(h),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: selected
                  ? const [Color(0xFF33496F), Color(0xFF1F2F4E)]
                  : const [Color(0xFF0D1626), Color(0xFF0A111D)],
            ),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? Kit2Colors.line : const Color(0x33D9A441),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? Kit2Colors.title : AppTheme.sand,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Recruit Tab

class _RecruitView extends StatefulWidget {
  const _RecruitView({
    required this.state,
    required this.city,
    required this.onPullResult,
  });

  final CityState state;
  final City city;
  final ValueChanged<HeroPullResult> onPullResult;

  @override
  State<_RecruitView> createState() => _RecruitViewState();
}

class _RecruitViewState extends State<_RecruitView> {
  String? _selectedBannerKey;

  String _resolvedBannerKey(HeroRecruitInfo recruit) {
    final keys = recruit.banners.map((b) => b.key).toList();
    if (_selectedBannerKey != null && keys.contains(_selectedBannerKey)) {
      return _selectedBannerKey!;
    }
    if (GuideStep.waitsAt(widget.city, 'heroes') && keys.contains('basic')) {
      return 'basic';
    }
    if (keys.contains('advanced')) return 'advanced';
    return keys.isNotEmpty ? keys.first : 'basic';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final heroes = widget.city.heroes;
    final recruit = heroes.recruit;
    final now = widget.state.now ?? DateTime.now().toUtc();

    if (heroes.hallLevel < 1) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1A28),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x55D9A441)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 42, color: AppTheme.sand),
                const SizedBox(height: 10),
                Text(
                  s.error('no_hero_hall'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.sand, fontSize: 15),
                ),
                const SizedBox(height: 12),
                const GoButton(to: CityDestination.building('hero_hall')),
              ],
            ),
          ),
        ),
      );
    }

    if (recruit.banners.isEmpty) {
      return const SizedBox.shrink();
    }

    final activeKey = _resolvedBannerKey(recruit);
    final banner = recruit.banners.firstWhere(
      (b) => b.key == activeKey,
      orElse: () => recruit.banners.first,
    );
    final isAdvanced = banner.key == 'advanced';
    final readyAt = recruit.freeReadyAt(banner.key);
    final left = readyAt == null || !readyAt.isAfter(now)
        ? Duration.zero
        : readyAt.difference(now);
    final freeReady = left == Duration.zero;
    final canSeal = recruit.summonSeals >= banner.sealCost;
    final busy = widget.state.busy;
    final guided = !isAdvanced && !busy && GuideStep.waitsAt(widget.city, 'heroes');
    final featuredHeroKey = recruit.heroOfTheMonth;

    Future<void> triggerPull(bool free) async {
      final res = await context
          .read<CityCubit>()
          .pullHero(banner: banner.key, free: free);
      if (res != null && context.mounted) {
        widget.onPullResult(res);
      }
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        GameAssetImage(
          assetPath: GameArt.summonBackground,
          fit: BoxFit.cover,
          decodeWidth: MediaQuery.sizeOf(context).width,
          fallback: const ColoredBox(color: Color(0xFF0A1220)),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x9908101C),
                Color(0x1808101C),
                Color(0xCC0A1220),
                Color(0xF50A1220),
              ],
              stops: [0.0, 0.38, 0.72, 1.0],
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Banner switcher (basic / advanced)
            if (recruit.banners.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: [
                    for (final (i, b) in recruit.banners.indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _BannerToggleChip(
                          label: s.bannerName(b.key),
                          selected: b.key == banner.key,
                          onTap: () =>
                              setState(() => _selectedBannerKey = b.key),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            // Featured Hero of the Month over summon_background
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final heroHeight = (box.maxHeight - 36).clamp(90.0, 260.0);
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      if (featuredHeroKey.isNotEmpty)
                        Positioned(
                          bottom: 24,
                          child: SizedBox(
                            height: heroHeight,
                            child: SoftEdgeHero(
                              heroKey: featuredHeroKey,
                              decodeWidth: 280,
                              fallback: const Icon(
                                Icons.auto_awesome,
                                size: 72,
                                color: Kit2Colors.title,
                              ),
                            ),
                          ),
                        ),
                      if (featuredHeroKey.isNotEmpty)
                        Positioned(
                          bottom: 4,
                          left: 12,
                          right: 12,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xD90A1220),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Kit2Colors.line),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${s.heroOfTheMonth}: ${s.hero(featuredHeroKey)}',
                                  maxLines: 1,
                                  style: const TextStyle(
                                    color: Kit2Colors.title,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            // Always-visible odds + pity info
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                decoration: BoxDecoration(
                  color: const Color(0xD90B1526),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x55D9A441)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          s.oddsLabel,
                          style: const TextStyle(
                            color: AppTheme.sand,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final entry in banner.odds.entries)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: _rarityColor(entry.key)
                                        .withValues(alpha: 0.24),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: _rarityColor(entry.key)
                                          .withValues(alpha: 0.8),
                                    ),
                                  ),
                                  child: Text(
                                    '${s.rarity(entry.key)} ${entry.value}%',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.ivory,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.pityLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.sand,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${recruit.advancedPity} / ${recruit.pityThreshold}',
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            color: Kit2Colors.title,
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Kit2Bar(
                      height: 7,
                      parts: [
                        (
                          recruit.pityThreshold <= 0
                              ? 0.0
                              : (recruit.advancedPity / recruit.pityThreshold)
                                  .clamp(0.0, 1.0),
                          Kit2Colors.line,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Two buttons ONLY: Free pull (or timer) + Seal pull
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: GuideSpotlight(
                      active: guided && freeReady,
                      circular: false,
                      child: GameButton(
                        label: freeReady ? s.freePull : s.formatClock(left),
                        icon: Icons.card_giftcard,
                        variant: GameButtonVariant.green,
                        height: 48,
                        enabled: freeReady && !busy,
                        onTap: () => triggerPull(true),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GuideSpotlight(
                      active: guided && !freeReady && canSeal,
                      circular: false,
                      child: GameButton(
                        label: s.pullSeals(banner.sealCost),
                        leading: const GameAssetImage(
                          assetPath: GameArt.summonSeal,
                          width: 20,
                          height: 20,
                          decodeWidth: 28,
                          fallback: Icon(Icons.verified,
                              size: 18, color: Color(0xFF241704)),
                        ),
                        variant: GameButtonVariant.gold,
                        height: 48,
                        enabled: canSeal && !busy,
                        onTap: () => triggerPull(false),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BannerToggleChip extends StatelessWidget {
  const _BannerToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: selected
                  ? const [Color(0xE633496F), Color(0xE61F2F4E)]
                  : const [Color(0xCC0D1626), Color(0xCC0A111D)],
            ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? Kit2Colors.line : const Color(0x55D9A441),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: selected ? Kit2Colors.title : AppTheme.sand,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Hero Detail Screen

enum _HeroDetailTab { stats, skills }

/// Full-screen Hero Detail (UI-3 #8): large portrait on `inside_hero_hall`,
/// Stats/Skills tabs (no lore text on server, no hero gear slots), and pinned
/// Level Up (green) / Star Up (gold) buttons at the bottom.
class HeroDetailScreen extends StatefulWidget {
  const HeroDetailScreen({super.key, required this.heroKey});

  final String heroKey;

  @override
  State<HeroDetailScreen> createState() => _HeroDetailScreenState();
}

class _HeroDetailScreenState extends State<HeroDetailScreen> {
  _HeroDetailTab _tab = _HeroDetailTab.stats;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        if (city == null) {
          return Kit2Screen(
            title: s.hero(widget.heroKey),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final heroes = city.heroes;
        final hero = heroes.byKey(widget.heroKey);
        if (hero == null) {
          return Kit2Screen(
            title: s.hero(widget.heroKey),
            body: const SizedBox.shrink(),
          );
        }

        final cubit = context.read<CityCubit>();
        final frame = _rarityFrame(hero.rarity);
        final color = _rarityColor(hero.rarity);

        final canRecruit = !hero.recruited &&
            heroes.hallLevel >= 1 &&
            hero.shards >= hero.recruitShards &&
            !state.busy;

        final canLevelUp = hero.recruited &&
            heroes.hallLevel >= 1 &&
            hero.level < heroes.levelCap &&
            hero.levelUpDinar != null &&
            state.amountOfType('dinar') >= hero.levelUpDinar! &&
            !state.busy;

        final canStarUp = hero.recruited &&
            hero.nextStarShards != null &&
            hero.shards >= hero.nextStarShards! &&
            !state.busy;

        final shardTarget =
            hero.recruited ? hero.nextStarShards : hero.recruitShards;

        return Kit2Screen(
          title: s.hero(hero.key),
          trailing: _DinarPill(amount: state.amountOfType('dinar')),
          bottom: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: const BoxDecoration(
              color: Color(0xF50A1220),
              border: Border(top: BorderSide(color: Color(0x44D9A441))),
            ),
            child: !hero.recruited
                ? GameButton(
                    label:
                        '${s.heroSummon} (${hero.shards}/${hero.recruitShards})',
                    icon: Icons.person_add,
                    variant: GameButtonVariant.green,
                    height: 48,
                    enabled: canRecruit,
                    onTap: () => cubit.recruitHero(hero.key),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (hero.xpNeeded != null)
                        _HeroXpBar(
                          xp: hero.xp,
                          needed: hero.xpNeeded!,
                          atCap: hero.level >= heroes.levelCap,
                        ),
                      const SizedBox(height: 8),
                      Row(
                    children: [
                      Expanded(
                        child: GameButton(
                          label: hero.level >= heroes.levelCap
                              ? s.heroLevelCap(heroes.levelCap)
                              : '${s.heroLevelUp} · ${s.compactAmount(hero.levelUpDinar ?? 0, rounding: CompactRounding.ceil)}',
                          icon: Icons.arrow_upward,
                          leading: hero.level >= heroes.levelCap
                              ? null
                              : const CurrencyIcon.dinar(size: 18),
                          variant: GameButtonVariant.green,
                          height: 48,
                          enabled: canLevelUp,
                          onTap: () => cubit.levelUpHero(hero.key),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GameButton(
                          label: hero.nextStarShards == null
                              ? s.heroMaxStars
                              : '${s.heroStarUp} (${hero.shards}/${hero.nextStarShards})',
                          icon: Icons.star,
                          variant: GameButtonVariant.gold,
                          height: 48,
                          enabled: canStarUp,
                          onTap: () => cubit.starUpHero(hero.key),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 46,
                        height: 48,
                        child: IconButton(
                          key: const ValueKey('hero_books_open'),
                          tooltip: s.heroBooks,
                          icon: const Icon(
                            Icons.menu_book,
                            color: Color(0xFFF2E2B8),
                          ),
                          onPressed: () =>
                              showHeroBooksSheet(context, heroKey: hero.key),
                        ),
                      ),
                    ],
                      ),
                    ],
                  ),
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Large hero portrait stage on inside_hero_hall
              SizedBox(
                height: 214,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GameAssetImage(
                      assetPath: GameArt.buildingInterior('hero_hall')!,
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
                      top: 4,
                      bottom: 24,
                      child: Center(
                        child: SoftEdgeHero(
                          heroKey: hero.key,
                          decodeWidth: 260,
                          fallback: Icon(
                            _heroEmblem(hero.specialty),
                            size: 88,
                            color: frame.first,
                          ),
                        ),
                      ),
                    ),
                    // Top-start rarity + scope pills
                    PositionedDirectional(
                      top: 8,
                      start: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: frame.first),
                            ),
                            child: Text(
                              s.rarity(hero.rarity),
                              style: TextStyle(
                                color: frame.first,
                                fontWeight: FontWeight.w900,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: const Color(0xB80A1220),
                              borderRadius: BorderRadius.circular(8),
                              border:
                                  Border.all(color: const Color(0x55D9A441)),
                            ),
                            child: Text(
                              s.heroScope(hero.scope),
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Bottom bar on stage: stars & level
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 6,
                      child: Row(
                        children: [
                          for (var i = 1; i <= 5; i++)
                            Icon(
                              i <= (hero.recruited ? hero.stars : 0)
                                  ? Icons.star
                                  : Icons.star_border,
                              size: 18,
                              color: const Color(0xFFF3CF7A),
                            ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xCC0A1220),
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: const Color(0x88D9A441)),
                            ),
                            child: Text(
                              hero.recruited
                                  ? '${s.level} ${hero.level}/${heroes.levelCap}'
                                  : '${hero.shards}/${hero.recruitShards} ${s.heroShards}',
                              style: const TextStyle(
                                color: Kit2Colors.title,
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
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
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: Kit2Tabs<_HeroDetailTab>(
                  current: _tab,
                  items: [
                    (
                      value: _HeroDetailTab.stats,
                      label: s.heroStatsTab,
                      count: 0,
                    ),
                    (
                      value: _HeroDetailTab.skills,
                      label: s.heroSkills,
                      count: 0,
                    ),
                  ],
                  onChanged: (t) => setState(() => _tab = t),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_tab == _HeroDetailTab.stats) ...[
                        Row(
                          children: [
                            Expanded(
                              child: _HeroStatBox(
                                label: s.heroAttack,
                                value: '${hero.stats.attack}',
                                icon: Icons.bolt,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _HeroStatBox(
                                label: s.heroDefense,
                                value: '${hero.stats.defense}',
                                icon: Icons.shield,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _HeroStatBox(
                                label: s.heroLeadership,
                                value: '${hero.stats.leadership}',
                                icon: Icons.groups,
                              ),
                            ),
                          ],
                        ),
                        if (shardTarget != null && shardTarget > 0) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Text(
                                s.heroShards,
                                style: const TextStyle(
                                  color: AppTheme.sand,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${hero.shards} / $shardTarget',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  color: Kit2Colors.title,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Kit2Bar(
                            height: 8,
                            parts: [
                              (
                                (hero.shards / shardTarget).clamp(0.0, 1.0),
                                Kit2Colors.line,
                              ),
                            ],
                          ),
                        ],
                        if (heroes.recruit.universalShards > 0 ||
                            hero.rarity == 'legendary') ...[
                          const SizedBox(height: 10),
                          _UniversalShardBox(
                            hero: hero,
                            recruit: heroes.recruit,
                            busy: state.busy,
                            onConvert: (count) =>
                                _confirmConvert(context, cubit, hero.key, count),
                          ),
                        ],
                        if (heroes.hallLevel < 1) ...[
                          const SizedBox(height: 8),
                          RequirementLine(
                            text: s.error('no_hero_hall'),
                            to: const CityDestination.building('hero_hall'),
                          ),
                        ] else if (hero.recruited && hero.levelUpDinar != null) ...[
                          const SizedBox(height: 8),
                          if (hero.level >= heroes.levelCap)
                            RequirementLine(
                              text: s.heroLevelCap(heroes.levelCap),
                              to: const CityDestination.building('hero_hall'),
                            )
                          else
                            MissingResources(
                              cost: {'dinar': hero.levelUpDinar!},
                              state: state,
                            ),
                        ],
                      ] else ...[
                        for (final skill in hero.skills)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0E1A28),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: skill.unlocked
                                      ? const Color(0x88D9A441)
                                      : const Color(0x335B6E82),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: skill.unlocked
                                          ? const Color(0xFF2D4D32)
                                          : const Color(0xFF162230),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.star,
                                          size: 13,
                                          color: skill.unlocked
                                              ? Kit2Colors.title
                                              : AppTheme.sand,
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          '${skill.unlockStar}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 12,
                                            color: skill.unlocked
                                                ? Kit2Colors.title
                                                : AppTheme.sand,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          s.heroSkill(skill.key),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: skill.unlocked
                                                ? AppTheme.ivory
                                                : AppTheme.sand,
                                          ),
                                        ),
                                        Text(
                                          '${s.stat(skill.stat)} ${AppStrings.ltr('+${(skill.value * 100).toStringAsFixed(1)}%')}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: skill.unlocked
                                                ? Kit2Colors.mine
                                                : const Color(0xFF7B8B9C),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                      if (state.actionError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          s.error(
                            state.actionError!.code,
                            network: state.actionError!.isNetwork,
                          ),
                          style: const TextStyle(color: Color(0xFFFF9A90)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _UniversalShardBox extends StatelessWidget {
  const _UniversalShardBox({
    required this.hero,
    required this.recruit,
    required this.busy,
    required this.onConvert,
  });

  final HeroInfo hero;
  final HeroRecruitInfo recruit;
  final bool busy;
  final ValueChanged<int> onConvert;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isLegendary = hero.rarity == 'legendary';
    final cap = recruit.legendaryUniversalWeeklyCap;
    final used = recruit.legendaryUniversalWeeklyUsed;
    final remaining = recruit.legendaryUniversalWeeklyRemaining;
    final capReached = isLegendary && remaining <= 0;
    final maxBatch = isLegendary
        ? (recruit.universalShards < remaining
            ? recruit.universalShards
            : remaining)
        : recruit.universalShards;
    final canConvert = !busy && recruit.universalShards > 0 && !capReached;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF171329),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: capReached
              ? const Color(0x99D9534F)
              : const Color(0x77C084FC),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome,
                  size: 18, color: Color(0xFFD8B4FE)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${s.universalShards}: ${s.exactAmount(recruit.universalShards)}',
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
              if (recruit.universalShards > 0)
                _ConvertButton(
                  label: AppStrings.ltr('+1'),
                  onPressed: canConvert ? () => onConvert(1) : null,
                ),
              if (maxBatch > 1) ...[
                const SizedBox(width: 8),
                _ConvertButton(
                  label: maxBatch == recruit.universalShards
                      ? s.all
                      : AppStrings.ltr('+$maxBatch'),
                  onPressed: canConvert ? () => onConvert(maxBatch) : null,
                ),
              ],
            ],
          ),
          if (isLegendary) ...[
            const SizedBox(height: 4),
            Text(
              s
                  .get('legendary_weekly_cap_status')
                  .replaceAll('{used}', '$used')
                  .replaceAll('{cap}', '$cap'),
              style: TextStyle(
                color: capReached ? const Color(0xFFFF9A90) : AppTheme.sand,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (capReached) ...[
              const SizedBox(height: 4),
              Text(
                s.get('legendary_weekly_cap_reached'),
                style: const TextStyle(
                  color: Color(0xFFFF9A90),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ConvertButton extends StatelessWidget {
  const _ConvertButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: Kit2Colors.title,
          disabledForegroundColor: AppTheme.sand,
          backgroundColor: const Color(0xFF2A2050),
          side: BorderSide(
            color: onPressed == null
                ? const Color(0x55D9A441)
                : Kit2Colors.line,
            width: 1.4,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: AppTheme.fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w900,
          ),
          minimumSize: const Size(52, 44),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
        child: Text(label),
      );
}

class _HeroStatBox extends StatelessWidget {
  const _HeroStatBox({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1A28),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x44D9A441)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          children: [
            Icon(icon, size: 17, color: Kit2Colors.line),
            const SizedBox(height: 3),
            Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 15,
                color: AppTheme.ivory,
              ),
            ),
            Text(
              label,
              style: const TextStyle(color: AppTheme.sand, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// Universal shards turned into a hero's shards can't be turned back.
Future<void> _confirmConvert(
    BuildContext context, CityCubit cubit, String heroKey, int count) async {
  final s = AppStrings.of(context);
  final sure = await confirmAction(
    context,
    title: s.get('convert_shards'),
    message:
        s.fillAll('convert_confirm', {
          'n': s.universalShardsReward(count),
          'name': s.hero(heroKey),
        }),
    confirmLabel: s.get('convert'),
  );
  if (!sure) return;
  await cubit.convertUniversalShards(heroKey: heroKey, count: count);
}

/// Thin xp line under the hero's level-up button: how far the next level is.
class _HeroXpBar extends StatelessWidget {
  const _HeroXpBar({
    required this.xp,
    required this.needed,
    required this.atCap,
  });

  final int xp;
  final int needed;
  final bool atCap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final ratio = atCap || needed <= 0 ? 1.0 : (xp / needed).clamp(0.0, 1.0);
    return Column(
      key: const ValueKey('hero_xp_bar'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              s.heroXp,
              style: const TextStyle(fontSize: 11, color: Color(0xFFB9C4D2)),
            ),
            const Spacer(),
            Text(
              '${s.compactAmount(xp)} / ${s.compactAmount(needed)}',
              style: const TextStyle(fontSize: 11, color: Color(0xFFB9C4D2)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: const Color(0xFF1B2A3C),
            valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF3FA45B)),
          ),
        ),
      ],
    );
  }
}
