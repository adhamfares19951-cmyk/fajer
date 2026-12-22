import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import 'slot_sheet.dart';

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
    final frame = _rarityFrame(rarity);
    final color = _rarityColor(rarity);

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: frame),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.45),
            blurRadius: 10,
          ),
        ],
      ),
      child: ClipOval(
        child: Image.asset(
          GameAssetImage.hero(heroKey),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => Image.asset(
            'assets/heroes/$heroKey.png',
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => _iconFallback(color),
          ),
        ),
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
    final frame = _rarityFrame(rarity);
    final color = _rarityColor(rarity);

    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: frame,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.4),
            blurRadius: 12,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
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
            GameAssetImage.hero(heroKey),
            fit: BoxFit.contain,
            alignment: Alignment.bottomCenter,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => Image.asset(
              'assets/heroes/$heroKey.png',
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => _iconFallback(color),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the full-screen Andalusian Hero Hall (Roster + Recruit).
Future<void> showHeroesScreen(
  BuildContext context, {
  HeroesTab initialTab = HeroesTab.roster,
}) {
  final cubit = context.read<CityCubit>()..clearActionError();

  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: HeroesScreen(initialTab: initialTab),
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

    return Scaffold(
      backgroundColor: const Color(0xFF0A131E),
      body: BlocBuilder<CityCubit, CityState>(
        builder: (context, state) {
          final city = state.city;
          if (city == null) {
            return const Center(child: CircularProgressIndicator());
          }

          final heroes = city.heroes;

          return DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.4),
                radius: 1.2,
                colors: [
                  Color(0xFF231D30),
                  Color(0xFF0F1826),
                  Color(0xFF070D15),
                ],
              ),
            ),
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _HeroesHeader(
                    title: s.building('hero_hall'),
                    subtitle: heroes.hallLevel > 0
                        ? '${s.level} ${heroes.hallLevel} · ${s.heroLevelCap(heroes.levelCap)}'
                        : s.error('no_hero_hall'),
                    summonSeals: heroes.recruit.summonSeals,
                    universalShards: heroes.recruit.universalShards,
                    onClose: () => Navigator.of(context).pop(),
                  ),
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 10),
                    child: _HeroesTabBar(
                      current: _tab,
                      onChanged: (t) {
                        context.read<CityCubit>().clearActionError();
                        setState(() => _tab = t);
                      },
                    ),
                  ),
                  if (state.actionError != null)
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 10),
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
            ),
          );
        },
      ),
    );
  }

  void _openHeroDetail(BuildContext context, String heroKey) {
    final cubit = context.read<CityCubit>()..clearActionError();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _HeroDetailSheet(heroKey: heroKey),
      ),
    );
  }

  void _showPullReveal(BuildContext context, HeroPullResult result) {
    final s = AppStrings.of(context);
    final frame = _rarityFrame(result.rarity);
    final color = _rarityColor(result.rarity);

    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsetsDirectional.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFA1B2B40), Color(0xFC0B141E)],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: frame.first, width: 2),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.55),
                blurRadius: 28,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                result.isDuplicate ? s.duplicateHeroTitle : s.newHeroTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: frame.first,
                ),
              ),
              const SizedBox(height: 16),
              HeroPortrait(
                heroKey: result.heroKey,
                heroName: s.hero(result.heroKey),
                rarity: result.rarity,
                specialty: 'all_command',
                size: 92,
              ),
              const SizedBox(height: 14),
              Text(
                s.hero(result.heroKey),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.ivory,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: frame.first),
                ),
                child: Text(
                  s.rarity(result.rarity),
                  style: TextStyle(
                    color: frame.first,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              if (result.isDuplicate) ...[
                const SizedBox(height: 10),
                Text(
                  s.shardsGained(result.shardsGained),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF8FCB92),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFD9A441),
                    foregroundColor: const Color(0xFF241704),
                  ),
                  child: const Text(
                    'OK',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Header & Tabs

class _HeroesHeader extends StatelessWidget {
  const _HeroesHeader({
    required this.title,
    required this.subtitle,
    required this.summonSeals,
    required this.universalShards,
    required this.onClose,
  });

  final String title;
  final String subtitle;
  final int summonSeals;
  final int universalShards;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0x44D9A441))),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: onClose,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF152538),
                border: Border.all(color: const Color(0x88D9A441)),
              ),
              child: const Icon(Icons.arrow_back_ios_new,
                  size: 17, color: Color(0xFFF3CF7A)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF3CF7A),
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppTheme.sand,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF281F3D), Color(0xFF141124)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0x99C084FC)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.auto_awesome,
                    size: 15, color: Color(0xFFD8B4FE)),
                const SizedBox(width: 4),
                Text(
                  '$universalShards',
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF21344A), Color(0xFF101C2B)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0x99D9A441)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const GameAssetImage(
                  assetPath: GameAssetImage.summonSeal,
                  width: 18,
                  height: 18,
                  fallback: Icon(Icons.verified,
                      size: 16, color: Color(0xFF63BD69)),
                ),
                const SizedBox(width: 4),
                Text(
                  '$summonSeals',
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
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

class _HeroesTabBar extends StatelessWidget {
  const _HeroesTabBar({required this.current, required this.onChanged});

  final HeroesTab current;
  final ValueChanged<HeroesTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final items = [
      (HeroesTab.roster, s.heroesTab, Icons.groups),
      (HeroesTab.recruit, s.recruitTab, Icons.auto_awesome),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF0C1520),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x66D9A441)),
      ),
      child: Row(
        children: [
          for (final (tab, label, icon) in items)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(tab),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    gradient: current == tab
                        ? const LinearGradient(
                            colors: [Color(0xFFE9BA58), Color(0xFFA86F16)],
                          )
                        : null,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 18,
                        color: current == tab
                            ? const Color(0xFF241704)
                            : AppTheme.sand,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: current == tab
                              ? const Color(0xFF241704)
                              : AppTheme.ivory,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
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

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final filters = <(String, String)>[
      ('all', s.get('all')),
      ('infantry', s.troop('infantry')),
      ('cavalry', s.troop('cavalry')),
      ('archer', s.troop('archer')),
      ('siege', s.troop('siege')),
      ('city', s.get('hero_filter_city')),
    ];

    final filtered = widget.heroes.roster.where((h) {
      if (_filter == 'all') return true;
      return h.troopType == _filter;
    }).toList()
      ..sort((a, b) {
        if (a.recruited != b.recruited) return a.recruited ? -1 : 1;
        final r = _rarityRank(b.rarity).compareTo(_rarityRank(a.rarity));
        if (r != 0) return r;
        return b.level.compareTo(a.level);
      });

    return Column(
      children: [
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
            itemCount: filters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final (key, label) = filters[idx];
              final selected = _filter == key;
              final count = key == 'all'
                  ? widget.heroes.roster.length
                  : widget.heroes.roster
                      .where((h) => h.troopType == key)
                      .length;
              return GestureDetector(
                onTap: () => setState(() => _filter = key),
                child: Container(
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFFD9A441)
                        : const Color(0xFF142130),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: selected
                          ? const Color(0xFFFFE096)
                          : const Color(0x55D9A441),
                    ),
                  ),
                  child: Text(
                    '$label ($count)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: selected
                          ? const Color(0xFF241704)
                          : AppTheme.ivory,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 24),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.78,
            ),
            itemCount: filtered.length,
            itemBuilder: (context, index) => _HeroCard(
              hero: filtered[index],
              isHeroOfMonth:
                  filtered[index].key == widget.heroes.recruit.heroOfTheMonth,
              onTap: () => widget.onTapHero(filtered[index]),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.hero,
    required this.isHeroOfMonth,
    required this.onTap,
  });

  final HeroInfo hero;
  final bool isHeroOfMonth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final frame = _rarityFrame(hero.rarity);
    final color = _rarityColor(hero.rarity);
    final canRecruit = !hero.recruited && hero.shards >= hero.recruitShards;
    final canStarUp = hero.recruited &&
        hero.nextStarShards != null &&
        hero.shards >= hero.nextStarShards!;

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: hero.recruited || canRecruit ? 1.0 : 0.65,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: frame,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              const BoxShadow(
                color: Color(0x88000000),
                blurRadius: 8,
                offset: Offset(0, 4),
              ),
              if (canRecruit || canStarUp)
                BoxShadow(
                  color: color.withValues(alpha: 0.5),
                  blurRadius: 12,
                ),
            ],
          ),
          child: Container(
            padding: const EdgeInsetsDirectional.all(10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.lerp(const Color(0xFF152233), color, 0.25)!,
                  const Color(0xFF0C1521),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: frame.first, width: 0.8),
                      ),
                      child: Text(
                        s.rarity(hero.rarity),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: frame.first,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (hero.recruited)
                      Text(
                        '${s.level} ${hero.level}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFF3CF7A),
                        ),
                      ),
                  ],
                ),
                const Spacer(),
                HeroPortrait(
                  heroKey: hero.key,
                  heroName: s.hero(hero.key),
                  rarity: hero.rarity,
                  specialty: hero.specialty,
                  size: 86,
                ),
                const Spacer(),
                Text(
                  s.hero(hero.key),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                    color: AppTheme.ivory,
                  ),
                ),
                if (isHeroOfMonth) ...[
                  const SizedBox(height: 2),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0x44F3CF7A),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFF3CF7A)),
                    ),
                    child: Text(
                      s.heroOfTheMonth,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFF0B8),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                if (hero.recruited)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 1; i <= 5; i++)
                        Icon(
                          i <= hero.stars ? Icons.star : Icons.star_border,
                          size: 14,
                          color: i <= hero.stars
                              ? const Color(0xFFF3CF7A)
                              : const Color(0x55CBB88B),
                        ),
                    ],
                  )
                else
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: canRecruit
                          ? const Color(0xFF2F6F36)
                          : const Color(0xFF132030),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: canRecruit
                            ? const Color(0xFF8FCB92)
                            : const Color(0x55D9A441),
                      ),
                    ),
                    child: Text(
                      '${hero.shards}/${hero.recruitShards} ${s.heroShards}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ivory,
                      ),
                    ),
                  ),
                if (hero.recruited && hero.nextStarShards != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    '${hero.shards}/${hero.nextStarShards} ${s.heroShards}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: canStarUp
                          ? const Color(0xFF8FCB92)
                          : AppTheme.sand,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Recruit Tab

class _RecruitView extends StatelessWidget {
  const _RecruitView({
    required this.state,
    required this.city,
    required this.onPullResult,
  });

  final CityState state;
  final City city;
  final ValueChanged<HeroPullResult> onPullResult;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final heroes = city.heroes;
    final recruit = heroes.recruit;
    final now = state.now ?? DateTime.now().toUtc();

    if (heroes.hallLevel < 1) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1A28),
              borderRadius: BorderRadius.circular(16),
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
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 24),
      children: [
        Container(
          margin: const EdgeInsetsDirectional.only(bottom: 12),
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1A28),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x6663BD69)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.verified,
                size: 18,
                color: Color(0xFF63BD69),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.summonSealsBalance(recruit.summonSeals),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: AppTheme.ivory,
                  ),
                ),
              ),
            ],
          ),
        ),
        for (final banner in recruit.banners)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 14),
            child: _BannerCard(
              banner: banner,
              recruit: recruit,
              city: city,
              busy: state.busy,
              now: now,
              onPull: (free) async {
                final res = await context
                    .read<CityCubit>()
                    .pullHero(banner: banner.key, free: free);
                if (res != null && context.mounted) {
                  onPullResult(res);
                }
              },
            ),
          ),
      ],
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({
    required this.banner,
    required this.recruit,
    required this.city,
    required this.busy,
    required this.now,
    required this.onPull,
  });

  final HeroBannerInfo banner;
  final HeroRecruitInfo recruit;
  final City city;
  final bool busy;
  final DateTime now;
  final Future<void> Function(bool free) onPull;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isAdvanced = banner.key == 'advanced';
    final readyAt = recruit.freeReadyAt(banner.key);
    final left = readyAt == null || !readyAt.isAfter(now)
        ? Duration.zero
        : readyAt.difference(now);
    final freeReady = left == Duration.zero;
    final canSeal = recruit.summonSeals >= banner.sealCost;

    return Container(
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isAdvanced
              ? const [Color(0xFF2B2040), Color(0xFF121728)]
              : const [Color(0xFF1A2B3C), Color(0xFF0E1824)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isAdvanced
              ? const Color(0xCCF3CF7A)
              : const Color(0x66D9A441),
          width: isAdvanced ? 1.6 : 1.1,
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x88000000), blurRadius: 10, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                isAdvanced ? Icons.auto_awesome : Icons.person_add_alt_1,
                color: const Color(0xFFF3CF7A),
                size: 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.bannerName(banner.key),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF3CF7A),
                  ),
                ),
              ),
              if (isAdvanced && recruit.heroOfTheMonth.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0x33F3CF7A),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFF3CF7A)),
                  ),
                  child: Text(
                    '${s.heroOfTheMonth}: ${s.hero(recruit.heroOfTheMonth)}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFFFF0B8),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Odds transparency (CLAUDE.md §8.4)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in banner.odds.entries)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _rarityColor(entry.key).withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _rarityColor(entry.key).withValues(alpha: 0.7),
                    ),
                  ),
                  child: Text(
                    '${s.rarity(entry.key)} ${entry.value}%',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ivory,
                    ),
                  ),
                ),
            ],
          ),
          if (isAdvanced) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  s.pityLabel,
                  style: const TextStyle(
                    color: AppTheme.sand,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  '${recruit.advancedPity} / ${recruit.pityThreshold}',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: Color(0xFFF3CF7A),
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: recruit.pityThreshold <= 0
                    ? 0
                    : (recruit.advancedPity / recruit.pityThreshold)
                        .clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: const Color(0xFF0A111A),
                color: const Color(0xFFE9A825),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _SummonBtn(
                  label: freeReady ? s.freePull : AppStrings.clock(left),
                  icon: Icons.card_giftcard,
                  enabled: freeReady && !busy,
                  gradient: const [Color(0xFF56AD5E), Color(0xFF2F6F36)],
                  foreground: Colors.white,
                  onTap: () => onPull(true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummonBtn(
                  label: s.pullSeals(banner.sealCost),
                  icon: Icons.verified,
                  enabled: canSeal && !busy,
                  gradient: const [Color(0xFFE9BA58), Color(0xFFA86F16)],
                  foreground: const Color(0xFF241704),
                  onTap: () => onPull(false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummonBtn extends StatelessWidget {
  const _SummonBtn({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.gradient,
    required this.foreground,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool enabled;
  final List<Color> gradient;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: enabled ? 1.0 : 0.45,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: gradient),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xCCFFF0C4)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: foreground),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Hero Detail Modal

class _HeroDetailSheet extends StatelessWidget {
  const _HeroDetailSheet({required this.heroKey});

  final String heroKey;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        if (city == null) return const SizedBox(height: 120);

        final heroes = city.heroes;
        final hero = heroes.byKey(heroKey);
        if (hero == null) return const SizedBox(height: 120);

        final cubit = context.read<CityCubit>();
        final frame = _rarityFrame(hero.rarity);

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
          ),
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .85,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 18, 22),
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
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        HeroFullPortrait(
                          heroKey: hero.key,
                          heroName: s.hero(hero.key),
                          rarity: hero.rarity,
                          specialty: hero.specialty,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.hero(hero.key),
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                  color: frame.first,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${s.rarity(hero.rarity)} · ${s.heroScope(hero.scope)}',
                                style: const TextStyle(
                                  color: AppTheme.sand,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  for (var i = 1; i <= 5; i++)
                                    Icon(
                                      i <= (hero.recruited ? hero.stars : 0)
                                          ? Icons.star
                                          : Icons.star_border,
                                      size: 16,
                                      color: const Color(0xFFF3CF7A),
                                    ),
                                  if (hero.recruited) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      '${s.level} ${hero.level}/${heroes.levelCap}',
                                      style: const TextStyle(
                                        color: AppTheme.ivory,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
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
                    const SizedBox(height: 14),
                    // Stats row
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
                    const SizedBox(height: 14),
                    Text(
                      s.heroSkills,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFF3CF7A),
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final skill in hero.skills)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsetsDirectional.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0E1A28),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: skill.unlocked
                                  ? const Color(0x88F3CF7A)
                                  : const Color(0x335B6E82),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: skill.unlocked
                                      ? const Color(0xFF2D4D32)
                                      : const Color(0xFF162230),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '★${skill.unlockStar}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                    color: skill.unlocked
                                        ? const Color(0xFFF3CF7A)
                                        : AppTheme.sand,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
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
                                      '${s.stat(skill.stat)} +${(skill.value * 100).toStringAsFixed(1)}%',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: skill.unlocked
                                            ? const Color(0xFF8FCB92)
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
                    const SizedBox(height: 10),
                    if (heroes.recruit.universalShards > 0 ||
                        hero.rarity == 'legendary') ...[
                      Builder(
                        builder: (_) {
                          final isLegendary = hero.rarity == 'legendary';
                          final cap = heroes.recruit.legendaryUniversalWeeklyCap;
                          final used =
                              heroes.recruit.legendaryUniversalWeeklyUsed;
                          final remaining =
                              heroes.recruit.legendaryUniversalWeeklyRemaining;
                          final capReached = isLegendary && remaining <= 0;
                          final maxBatch = isLegendary
                              ? (heroes.recruit.universalShards < remaining
                                  ? heroes.recruit.universalShards
                                  : remaining)
                              : heroes.recruit.universalShards;
                          final canConvert = !state.busy &&
                              heroes.recruit.universalShards > 0 &&
                              !capReached;

                          return Container(
                            padding: const EdgeInsetsDirectional.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF171329),
                              borderRadius: BorderRadius.circular(12),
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
                                        '${s.universalShards}: ${heroes.recruit.universalShards}',
                                        style: const TextStyle(
                                          color: AppTheme.ivory,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                    if (heroes.recruit.universalShards > 0)
                                      TextButton(
                                        onPressed: canConvert
                                            ? () =>
                                                cubit.convertUniversalShards(
                                                  heroKey: hero.key,
                                                  count: 1,
                                                )
                                            : null,
                                        style: TextButton.styleFrom(
                                          foregroundColor:
                                              const Color(0xFFD8B4FE),
                                          minimumSize: const Size(0, 32),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8),
                                        ),
                                        child: const Text('+1'),
                                      ),
                                    if (maxBatch > 1)
                                      TextButton(
                                        onPressed: canConvert
                                            ? () =>
                                                cubit.convertUniversalShards(
                                                  heroKey: hero.key,
                                                  count: maxBatch,
                                                )
                                            : null,
                                        style: TextButton.styleFrom(
                                          foregroundColor:
                                              const Color(0xFFF3CF7A),
                                          minimumSize: const Size(0, 32),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8),
                                        ),
                                        child: Text(
                                          maxBatch ==
                                                  heroes.recruit.universalShards
                                              ? s.all
                                              : '+$maxBatch',
                                        ),
                                      ),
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
                                      color: capReached
                                          ? const Color(0xFFFF9A90)
                                          : AppTheme.sand,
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
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (!hero.recruited)
                      _SummonBtn(
                        label:
                            '${s.heroSummon} (${hero.shards}/${hero.recruitShards})',
                        icon: Icons.person_add,
                        enabled: canRecruit,
                        gradient: const [Color(0xFFE9BA58), Color(0xFFA86F16)],
                        foreground: const Color(0xFF241704),
                        onTap: () => cubit.recruitHero(hero.key),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: _SummonBtn(
                              label: hero.level >= heroes.levelCap
                                  ? s.heroLevelCap(heroes.levelCap)
                                  : '${s.heroLevelUp} · ${formatAmount(hero.levelUpDinar ?? 0)}',
                              icon: Icons.arrow_upward,
                              enabled: canLevelUp,
                              gradient: const [
                                Color(0xFF3E7CB1),
                                Color(0xFF214A6E),
                              ],
                              foreground: Colors.white,
                              onTap: () => cubit.levelUpHero(hero.key),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _SummonBtn(
                              label: hero.nextStarShards == null
                                  ? s.heroMaxStars
                                  : '${s.heroStarUp} (${hero.shards}/${hero.nextStarShards})',
                              icon: Icons.star,
                              enabled: canStarUp,
                              gradient: const [
                                Color(0xFFE9BA58),
                                Color(0xFFA86F16),
                              ],
                              foreground: const Color(0xFF241704),
                              onTap: () => cubit.starUpHero(hero.key),
                            ),
                          ),
                        ],
                      ),
                    if (state.actionError != null) ...[
                      const SizedBox(height: 10),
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
          ),
        );
      },
    );
  }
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
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x44D9A441)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 17, color: const Color(0xFFF3CF7A)),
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
    );
  }
}
