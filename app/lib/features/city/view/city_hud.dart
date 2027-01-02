import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/ui/size_reporter.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/emir_portrait.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../../rally/view/war_screen.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import 'exposed_banner.dart';
import '../data/city_badges.dart';
import '../data/city_destination.dart';
import 'army_sheet.dart';
import 'count_badge.dart';
import 'events_screen.dart';
import '../data/guide_step.dart';
import 'guide_spotlight.dart';
import 'last_chat_strip.dart';
import 'tutorial_banner.dart';
import '../../rally/view/incoming_attack_banner.dart';

/// Everything that floats over the city: the emir, power and gold on top,
/// resources under them, event buttons on the side, the main menu at the bottom.
class CityHud extends StatelessWidget {
  const CityHud({
    super.key,
    required this.state,
    required this.sideMenuOpen,
    required this.onToggleSideMenu,
    required this.onAvatar,
    required this.onBuilderTap,
    required this.onArmyTap,
    required this.onResearchTap,
    required this.onHeroesTap,
    required this.onBagTap,
    required this.onForgeTap,
    required this.onMapTap,
    required this.onAllianceTap,
    required this.onEventsTap,
    required this.onShopTap,
    required this.onTutorialClaim,
    required this.onTutorialSkip,
    required this.onSettingsTap,
    required this.onGo,
    this.onMailTap,
    this.onSocialTap,
    this.onRankingsTap,
    this.onTopHeight,
    this.badges = const CityBadges(),
  });

  final CityState state;
  final bool sideMenuOpen;
  final VoidCallback onToggleSideMenu;
  final VoidCallback onAvatar;
  final void Function(BuildAction action) onBuilderTap;
  final void Function(ArmyTab tab) onArmyTap;
  final VoidCallback onResearchTap;
  final VoidCallback onHeroesTap;
  final VoidCallback onBagTap;
  final VoidCallback onForgeTap;
  final VoidCallback onMapTap;
  final VoidCallback onAllianceTap;
  final void Function(EventsTab tab) onEventsTap;
  final VoidCallback onShopTap;
  final void Function(String stepKey) onTutorialClaim;
  final VoidCallback onTutorialSkip;
  final VoidCallback onSettingsTap;
  final void Function(CityDestination to) onGo;
  final VoidCallback? onMailTap;
  final VoidCallback? onSocialTap;
  final VoidCallback? onRankingsTap;

  /// Told how tall the bars at the top are, so the city can start below them.
  final ValueChanged<double>? onTopHeight;
  final CityBadges badges;

  void _soon(BuildContext context) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(AppStrings.of(context).comingSoon),
          duration: const Duration(seconds: 1)));
  }

  @override
  Widget build(BuildContext context) {
    final city = state.city!;
    final s = AppStrings.of(context);
    final now = state.now ?? DateTime.now().toUtc();
    bool canFinishFree(Duration left) => city.starterSpeedupsFor(left) > 0;
    final guide = GuideStep.of(city);
    final spotlightHint = guide == null || guide.ready ? null : guide.hint;

    return SafeArea(
      child: Column(
        children: [
          // ---- top
          HeightReporter(
            onHeight: onTopHeight ?? (_) {},
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TopBar(
                    city: city,
                    emirBadge: badges.emir,
                    onAvatar: onAvatar,
                    onShop: onShopTap),
                const SizedBox(height: 6),
                _ResourceRow(state: state),
                IncomingAttackBanner(
                  city: city,
                  now: now,
                ),
                // Night 3 / stage 4: no shield, no soldier at home, resources above the protected.
                ExposedBanner(
                  city: city,
                  now: now,
                  onShield: onShopTap,
                  onRecall: () => showWarScreen(context, initialTab: 1),
                ),
                if (city.tutorial != null &&
                    (city.tutorial!['active'] as bool? ?? false)) ...[
                  const SizedBox(height: 6),
                  TutorialBanner(
                    tutorial: city.tutorial!,
                    busy: state.busy,
                    onClaim: onTutorialClaim,
                    onSkip: onTutorialSkip,
                    onNavigateHint: (hint) {
                      if (hint == 'army') {
                        onArmyTap(ArmyTab.train);
                      } else if (hint == 'research') {
                        if ((city.buildingOfType('house_of_wisdom')?.level ??
                                0) >
                            0) {
                          onResearchTap();
                        } else {
                          onGo(const CityDestination.building(
                              'house_of_wisdom'));
                        }
                      } else if (hint == 'heroes') {
                        onHeroesTap();
                      } else if (hint == 'map') {
                        onMapTap();
                      } else if (hint == 'mail') {
                        onMailTap?.call();
                      } else if (hint == 'tasks') {
                        onEventsTap(EventsTab.daily);
                      } else if (hint == 'palace' ||
                          hint == 'warehouse' ||
                          hint == 'hero_hall' ||
                          hint == 'hospital') {
                        onGo(CityDestination.building(hint));
                      } else {
                        onGo(CityDestination.upgradeAny);
                      }
                    },
                  ),
                ],
                if (city.hungry) ...[
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: () => onArmyTap(ArmyTab.overview),
                    child: Container(
                      padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xE68F251F),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFF9A90)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              size: 15, color: Color(0xFFFFD6D1)),
                          const SizedBox(width: 5),
                          Text(
                            s.hungryBadge,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // ---- events on the side: only the room the top and the bottom leave free
          Expanded(
            child: LayoutBuilder(
              builder: (context, room) => Align(
                alignment: AlignmentDirectional.topEnd,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(top: 6, end: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (onRankingsTap != null) ...[
                        _SmallTopButton(
                          icon: Icons.emoji_events_outlined,
                          menuArt: 'ranking',
                          label: s.rankingsTitle,
                          onTap: onRankingsTap!,
                        ),
                        const SizedBox(width: 4),
                      ],
                      if (onMailTap != null) ...[
                        GuideSpotlight(
                          active: spotlightHint == 'mail',
                          arrowOnTop: false,
                          circular: false,
                          child: _SmallTopButton(
                            icon: Icons.mail,
                            menuArt: 'mail',
                            label: s.mailTitle,
                            badge: badges.mail,
                            onTap: onMailTap!,
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      if (onSocialTap != null) ...[
                        _SmallTopButton(
                          key: const ValueKey('hud_social'),
                          icon: Icons.forum,
                          label: s.socialTitle,
                          badge: badges.social,
                          onTap: onSocialTap!,
                        ),
                        const SizedBox(width: 4),
                      ],
                      _SmallTopButton(
                        icon: Icons.settings,
                        menuArt: 'settings',
                        label: s.settingsTitle,
                        onTap: onSettingsTap,
                      ),
                      SideMenu(
                        open: sideMenuOpen,
                        maxHeight: room.maxHeight - 6,
                        onToggle: onToggleSideMenu,
                        onEventsTap: onEventsTap,
                        badges: badges,
                        spotlightHint: spotlightHint,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // ---- bottom
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (city.forge.actions.isNotEmpty) ...[
                _ForgePill(
                  action: city.forge.actions.first,
                  now: now,
                  freeSpeedup:
                      canFinishFree(city.forge.actions.first.leftAt(now)),
                  onTap: onForgeTap,
                ),
                const SizedBox(height: 6),
              ],
              if (city.research.actions.isNotEmpty) ...[
                _ResearchPill(
                  action: city.research.actions.first,
                  now: now,
                  freeSpeedup:
                      canFinishFree(city.research.actions.first.leftAt(now)),
                  onTap: onResearchTap,
                ),
                const SizedBox(height: 6),
              ],
              if (city.army.allCampActions.isNotEmpty) ...[
                () {
                  final sorted = [...city.army.allCampActions]
                    ..sort((a, b) => a.finishesAt.compareTo(b.finishesAt));
                  final soonest = sorted.first;
                  return _TroopPill(
                    action: soonest,
                    now: now,
                    freeSpeedup: canFinishFree(soonest.leftAt(now)),
                    icon: soonest.isUpgrade
                        ? Icons.upgrade
                        : Icons.military_tech,
                    onTap: () => onArmyTap(
                      soonest.troopType == 'siege'
                          ? ArmyTab.siege
                          : ArmyTab.train,
                    ),
                  );
                }(),
                const SizedBox(height: 6),
              ],
              if (city.army.healActions.isNotEmpty) ...[
                _TroopPill(
                  action: city.army.healActions.first,
                  now: now,
                  freeSpeedup:
                      canFinishFree(city.army.healActions.first.leftAt(now)),
                  icon: Icons.local_hospital,
                  onTap: () => onArmyTap(ArmyTab.heal),
                ),
                const SizedBox(height: 6),
              ],
              _BuilderPill(state: state, onTap: onBuilderTap),
              const SizedBox(height: 8),
              LastChatStrip(alliance: city.alliance),
              _BottomMenu(
                  badges: badges,
                  spotlightHint: spotlightHint,
                  onTap: (key) {
                    if (key == 'map') {
                      onMapTap();
                    } else if (key == 'alliance') {
                      onAllianceTap();
                    } else if (key == 'army') {
                      onArmyTap(spotlightHint == 'army'
                          ? ArmyTab.train
                          : ArmyTab.overview);
                    } else if (key == 'heroes') {
                      onHeroesTap();
                    } else if (key == 'bag') {
                      onBagTap();
                    } else {
                      _soon(context);
                    }
                  }),
            ],
          ),
        ],
      ),
    );
  }
}

/// Gifts, tasks and events: a 48dp column that folds behind its arrow. With little room
/// under it the buttons stand side by side, so they never cover the timers below.
class SideMenu extends StatelessWidget {
  const SideMenu({
    super.key,
    required this.open,
    required this.onToggle,
    required this.onEventsTap,
    this.maxHeight = double.infinity,
    this.badges = const CityBadges(),
    this.spotlightHint,
  });

  final bool open;
  final double maxHeight;
  final VoidCallback onToggle;
  final void Function(EventsTab tab) onEventsTap;
  final CityBadges badges;
  final String? spotlightHint;

  int _count(String key) => switch (key) {
        'gifts' => badges.gifts,
        'tasks' => badges.tasks,
        _ => badges.events,
      };

  static const _items = [
    ('gifts', Icons.card_giftcard, 'gifts', Color(0xFFB23A2E), EventsTab.signIn),
    ('tasks', Icons.assignment_turned_in, 'quests', Color(0xFF2F6E8E), EventsTab.daily),
    ('events', Icons.celebration, 'events', Color(0xFF7A4FA0), EventsTab.calendar),
  ];

  /// The fold arrow, and one button with its name and the gap over it.
  static const _arrowHeight = 32.0;

  double _buttonHeight(BuildContext context) =>
      59 + MediaQuery.textScalerOf(context).scale(10.5) * 1.5;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final fits = !maxHeight.isFinite
        ? _items.length
        : ((maxHeight - _arrowHeight) / _buttonHeight(context)).floor();
    final perColumn = fits.clamp(0, _items.length);
    // No room for even one button: they wait behind the arrow.
    final shown = open && perColumn > 0;

    Widget button((String, IconData, String, Color, EventsTab) item) {
      final (key, icon, menuArt, color, tab) = item;
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: GuideSpotlight(
          active: spotlightHint == key,
          arrowBeside: true,
          child: _RoundButton(
            icon: icon,
            menuArt: menuArt,
            label: s.menu(key),
            color: color,
            size: 48,
            badge: _count(key),
            onTap: () => onEventsTap(
              key == 'tasks' && badges.titlesOnly ? EventsTab.titles : tab,
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        GuideSpotlight(
          active: !shown && spotlightHint == 'tasks',
          arrowOnTop: false,
          circular: false,
          child: _SmallTopButton(
            icon: shown ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
            label: s.get(shown ? 'side_menu_hide' : 'side_menu_show'),
            onTap: onToggle,
            // Folded, the arrow speaks for the buttons behind it.
            badge: shown ? 0 : badges.side,
          ),
        ),
        // Only folding is animated: when the room itself shrinks the new shape has to
        // fit at once, hence the key.
        AnimatedSize(
          key: ValueKey(perColumn),
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.topCenter,
          // The guide's arrow stands outside the buttons.
          clipBehavior: Clip.none,
          child: shown
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The first column keeps the edge; the next ones go inwards.
                    for (var from =
                            (_items.length - 1) ~/ perColumn * perColumn;
                        from >= 0;
                        from -= perColumn)
                      Padding(
                        padding: EdgeInsetsDirectional.only(
                            end: from == 0 ? 0 : 6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final item
                                in _items.skip(from).take(perColumn))
                              button(item),
                          ],
                        ),
                      ),
                  ],
                )
              : const SizedBox(width: 48),
        ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar(
      {required this.city,
      required this.onAvatar,
      required this.onShop,
      required this.emirBadge});

  final City city;
  final int emirBadge;
  final VoidCallback onAvatar;
  final VoidCallback onShop;

  static const _goldBright = Color(0xFFF3CF7A);
  static const _goldRim = Color(0xFFD9A441);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 10, 8),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF00B141E), Color(0xA60B141E), Color(0x000B141E)],
        ),
      ),
      child: Row(
        children: [
          // Emir portrait framed in a brushed-gold ring with the palace level.
          GestureDetector(
            onTap: onAvatar,
            child: CountBadge(
              count: emirBadge,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    padding: const EdgeInsets.all(2.5),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [_goldBright, _goldRim, Color(0xFF7D5413)],
                      ),
                      boxShadow: [
                        BoxShadow(
                            color: Color(0x99000000),
                            blurRadius: 8,
                            offset: Offset(0, 3)),
                      ],
                    ),
                    child: const ClipOval(child: EmirPortrait.face()),
                  ),
                  PositionedDirectional(
                    bottom: -3,
                    start: -3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 1.5),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [_goldBright, _goldRim]),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                            color: const Color(0xFF4A3109), width: 1),
                        boxShadow: const [
                          BoxShadow(color: Color(0x77000000), blurRadius: 4)
                        ],
                      ),
                      child: Text(
                        '${city.palaceLevel}',
                        style: const TextStyle(
                            color: Color(0xFF1A1205),
                            fontWeight: FontWeight.w900,
                            fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Big fonts shrink the name instead of cutting it.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    city.name,
                    maxLines: 1,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: AppTheme.ivory,
                      shadows: [
                        Shadow(
                            color: Colors.black,
                            blurRadius: 6,
                            offset: Offset(0, 1))
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                _Pill(
                  icon: Icons.shield,
                  iconColor: const Color(0xFF8EC5FF),
                  text: s.compactAmount(city.power),
                  numericValue: city.power,
                  formatter: s.compactAmount,
                ),
              ],
            ),
          ),
          // Ornate gold shop pill.
          GestureDetector(
            onTap: onShop,
            child: Container(
              padding: const EdgeInsetsDirectional.fromSTEB(8, 5, 13, 5),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFE9BA58), Color(0xFFA86F16)],
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFFFEDC2), width: 1.4),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x88000000),
                      blurRadius: 6,
                      offset: Offset(0, 2)),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.storefront,
                      color: Color(0xFF281A04), size: 19),
                  const SizedBox(width: 4),
                  Text(
                    s.menu('shop'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF281A04),
                        fontSize: 13),
                  ),
                  Container(
                    width: 1,
                    height: 16,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: const Color(0x55281A04),
                  ),
                  const CurrencyIcon.gold(size: 20),
                  const SizedBox(width: 3),
                  AnimatedCounter(
                    value: city.gold,
                    formatter: (v) => NumberFormat.decimalPattern('en').format(v),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      shadows: [
                        Shadow(color: Color(0xAA000000), blurRadius: 3)
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResourceRow extends StatelessWidget {
  const _ResourceRow({required this.state});

  final CityState state;

  void _showResourceDetail(
    BuildContext context,
    ResourceStock stock,
    double live,
  ) {
    final s = AppStrings.of(context);
    final over = live > stock.capacity;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => GameDialog(
        title: s.resource(stock.type),
        actions: [
          GameButton(
            label: s.ok,
            onTap: () => Navigator.of(dialogContext).pop(),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ResourceIcon(stock.type, size: 28),
                const SizedBox(width: 10),
                Text(
                  s.exactAmount(live.floor()),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: over
                        ? GameResourceBar.overCapacityTextColor
                        : AppTheme.ivory,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '${s.warehouseCapacity}: ${AppStrings.ltr(s.exactAmount(stock.capacity))}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.sand, fontSize: 13),
            ),
            if (over) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0x333CC8E8),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: GameResourceBar.overCapacityBorderColor),
                ),
                child: Text(
                  s.productionPausedOverCapacity,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: GameResourceBar.overCapacityTextColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final city = state.city!;
    final s = AppStrings.of(context);
    final visibleResources = city.resources.where((stock) {
      if (stock.type != 'iron') return true;
      return city.palaceLevel >= 15 || state.amountOf(stock) > 0;
    }).toList();
    final compact = visibleResources.length >= 5;

    return Padding(
      padding: EdgeInsetsDirectional.symmetric(horizontal: compact ? 4 : 8),
      child: Row(
        children: [
          for (final stock in visibleResources)
            Expanded(
              child: Padding(
                padding: EdgeInsetsDirectional.symmetric(
                    horizontal: compact ? 1.5 : 2),
                child: Builder(
                  builder: (_) {
                    final live = state.amountOf(stock);
                    return GestureDetector(
                      onTap: () => _showResourceDetail(context, stock, live),
                      child: GameResourceBar(
                        icon: ResourceIcon(stock.type, size: compact ? 12 : 13),
                        text: s.compactAmount(live,
                            rounding: CompactRounding.floor),
                        numericValue: live.floor(),
                        formatter: (v) =>
                            s.compactAmount(v, rounding: CompactRounding.floor),
                        full: live >= stock.capacity,
                        overCapacity: live > stock.capacity,
                        height: compact ? 26 : 28,
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.iconColor,
    required this.text,
    this.numericValue,
    this.formatter,
  });

  final IconData icon;
  final Color iconColor;
  final String text;
  final int? numericValue;
  final String Function(int value)? formatter;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(6, 4, 8, 4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xDE162536), Color(0xDE0C1520)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0x99D9A441),
          width: 1.1,
        ),
        boxShadow: const [
          BoxShadow(
              color: Color(0x66000000), blurRadius: 4, offset: Offset(0, 1))
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: iconColor),
          const SizedBox(width: 4),
          Flexible(
            child: numericValue != null && formatter != null
                // Shrinks instead of cutting digits at a large device font.
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AnimatedCounter(
                      value: numericValue!,
                      formatter: formatter!,
                      style: const TextStyle(
                        color: AppTheme.ivory,
                        fontWeight: FontWeight.w900,
                        fontSize: 12.5,
                      ),
                    ),
                  )
                : Text(
                    text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  color: AppTheme.ivory),
            ),
          ),
        ],
      ),
    );
  }
}

/// The 48×32 pills on top of the side column: fold arrow and settings.
class _SmallTopButton extends StatelessWidget {
  const _SmallTopButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.menuArt,
    this.badge = 0,
  });

  final IconData icon;
  final String? menuArt;
  final String label;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 32,
            child: Center(
              child: CountBadge(
                count: badge,
                child: Container(
                  width: 40,
                  height: 24,
                  decoration: BoxDecoration(
                    color: const Color(0xDE0C1520),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0x99D9A441)),
                  ),
                  child: menuArt == null
                      ? Icon(icon, size: 20, color: const Color(0xFFF3CF7A))
                      : Padding(
                          padding: const EdgeInsets.all(2),
                          child: GameAssetImage(
                            assetPath: GameArt.menu(menuArt!),
                            width: 20,
                            height: 20,
                            decodeWidth: 24,
                            fallback: Icon(icon,
                                size: 18, color: const Color(0xFFF3CF7A)),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton(
      {required this.icon,
      required this.label,
      required this.color,
      required this.onTap,
      this.menuArt,
      this.size = 52,
      this.badge = 0});

  final IconData icon;
  final String? menuArt;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final double size;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CountBadge(
            count: badge,
            child: Container(
              width: size,
              height: size,
              padding: const EdgeInsets.all(2.2),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFF6D98B),
                    Color(0xFFC68E2D),
                    Color(0xFF754E10)
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                      color: Color(0x99000000),
                      blurRadius: 6,
                      offset: Offset(0, 3))
                ],
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.3, -0.35),
                    radius: 0.9,
                    colors: [
                      Color.lerp(color, Colors.white, .28)!,
                      color,
                      Color.lerp(color, Colors.black, .35)!
                    ],
                  ),
                  border: Border.all(color: const Color(0x6612100A), width: 1),
                ),
                child: menuArt == null
                    ? Icon(
                        icon,
                        color: const Color(0xFFFFF8E8),
                        size: size * .48,
                        shadows: const [
                          Shadow(
                              color: Color(0x99000000),
                              blurRadius: 3,
                              offset: Offset(0, 1))
                        ],
                      )
                    : Padding(
                        padding: EdgeInsets.all(size * .14),
                        child: GameAssetImage(
                          assetPath: GameArt.menu(menuArt!),
                          width: size * .64,
                          height: size * .64,
                          decodeWidth: size,
                          fallback: Icon(
                            icon,
                            color: const Color(0xFFFFF8E8),
                            size: size * .48,
                          ),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [Color(0xDE162536), Color(0xDE0C1520)]),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: const Color(0x77D9A441), width: 0.8),
              boxShadow: const [
                BoxShadow(color: Color(0x66000000), blurRadius: 3)
              ],
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ivory),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Green tag beside a timer that a free starter speed-up can finish.
class _FreeSpeedupMark extends StatelessWidget {
  const _FreeSpeedupMark();

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsetsDirectional.only(start: 8),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: const Color(0xFF2F7D3B),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFBFF0C4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.bolt, size: 12, color: Colors.white),
            Text(
              AppStrings.of(context).get('speedup_free_mark'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      );
}

class _ForgePill extends StatelessWidget {
  const _ForgePill({
    required this.action,
    required this.now,
    required this.freeSpeedup,
    required this.onTap,
  });

  final ForgeAction action;
  final DateTime now;

  /// A free starter speed-up can finish this timer now.
  final bool freeSpeedup;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final left = action.leftAt(now);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsetsDirectional.symmetric(horizontal: 16),
        padding: const EdgeInsetsDirectional.fromSTEB(8, 5, 14, 5),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xEB2F1F12), Color(0xEB1A1109)],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFE9A825), width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.handyman, size: 16, color: Color(0xFFF3CF7A)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '${s.setName(action.setKey)} · ${s.slotName(action.slotType)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ivory,
                  fontSize: 12.5,
                ),
              ),
            ),
            if (freeSpeedup) const _FreeSpeedupMark(),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  s.formatClock(left),
                  style: const TextStyle(
                    color: Color(0xFFF3CF7A),
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResearchPill extends StatelessWidget {
  const _ResearchPill({
    required this.action,
    required this.now,
    required this.freeSpeedup,
    required this.onTap,
  });

  final ResearchAction action;
  final DateTime now;

  /// A free starter speed-up can finish this timer now.
  final bool freeSpeedup;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final left = action.leftAt(now);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsetsDirectional.symmetric(horizontal: 16),
        padding: const EdgeInsetsDirectional.fromSTEB(8, 5, 14, 5),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xEB152A40), Color(0xEB0B1726)],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFF7CB9E8), width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.science, size: 16, color: Color(0xFF7CB9E8)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '${s.tech(action.techKey)} ${s.arrow} ${s.level} ${action.toLevel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ivory,
                  fontSize: 12.5,
                ),
              ),
            ),
            if (freeSpeedup) const _FreeSpeedupMark(),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  s.formatClock(left),
                  style: const TextStyle(
                    color: Color(0xFF7CB9E8),
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TroopPill extends StatelessWidget {
  const _TroopPill({
    required this.action,
    required this.now,
    required this.freeSpeedup,
    required this.icon,
    required this.onTap,
  });

  final TroopAction action;
  final DateTime now;

  /// A free starter speed-up can finish this timer now.
  final bool freeSpeedup;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final left = action.leftAt(now);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsetsDirectional.symmetric(horizontal: 16),
        padding: const EdgeInsetsDirectional.fromSTEB(8, 5, 14, 5),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xEB2A1C1A), Color(0xEB170E0D)],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFF3CF7A), width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: const Color(0xFFF3CF7A)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '${s.compactAmount(action.count)} ${s.troop(action.troopType)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ivory,
                  fontSize: 12.5,
                ),
              ),
            ),
            if (freeSpeedup) const _FreeSpeedupMark(),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  s.formatClock(left),
                  style: const TextStyle(
                    color: Color(0xFFF3CF7A),
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BuilderPill extends StatelessWidget {
  const _BuilderPill({required this.state, required this.onTap});

  final CityState state;
  final void Function(BuildAction action) onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final now = state.now ?? DateTime.now().toUtc();
    final sortedActions = [...city.actions]
      ..sort((a, b) {
        final byStart = a.startedAt.compareTo(b.startedAt);
        return byStart != 0 ? byStart : a.id.compareTo(b.id);
      });
    final firstAction = sortedActions.isNotEmpty ? sortedActions[0] : null;
    final secondAction = sortedActions.length > 1 ? sortedActions[1] : null;
    final secondUnlocked = city.rules.builderQueues >= 2;

    Widget slotCard({
      required Key slotKey,
      required int index,
      required BuildAction? action,
      required bool locked,
    }) {
      final left = action?.leftAt(now);
      final freeSpeedup = left != null && city.starterSpeedupsFor(left) > 0;
      return Expanded(
        child: GestureDetector(
          key: slotKey,
          onTap: action == null ? null : () => onTap(action),
          child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(6, 5, 8, 5),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: locked
                    ? const [Color(0xD6121C26), Color(0xD60A1118)]
                    : const [Color(0xEB172738), Color(0xEB0D1621)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: locked
                    ? const Color(0x669AA5B1)
                    : action == null
                        ? const Color(0xAA8FCB92)
                        : const Color(0xFFF3CF7A),
                width: 1.2,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x88000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: locked
                          ? const [Color(0xFF4B5563), Color(0xFF2E3540)]
                          : action == null
                              ? const [Color(0xFF539A5B), Color(0xFF2F6335)]
                              : const [Color(0xFFE3AE4B), Color(0xFF9C6613)],
                    ),
                    border:
                        Border.all(color: const Color(0x88FFFFFF), width: 0.8),
                  ),
                  child: locked
                      ? const Icon(
                          Icons.lock_outline,
                          size: 13,
                          color: Colors.white,
                        )
                      : GameAssetImage(
                          assetPath: GameArt.menu('builder'),
                          width: 15,
                          height: 15,
                          decodeWidth: 24,
                          fallback: const Icon(
                            Icons.handyman,
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          locked
                              ? s.builderSlot(index)
                              : action == null
                                  ? '${s.builderSlot(index)} · ${s.builderIdleShort}'
                                  : '${s.building(action.buildingType)} · ${action.toLevel}',
                          maxLines: 1,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: locked ? AppTheme.sand : AppTheme.ivory,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      if (locked)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            s.secondBuilderLocked(
                                city.rules.secondBuilderPalaceLevel),
                            maxLines: 1,
                            style: const TextStyle(
                              color: Color(0xFFC5B89E),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      else if (action != null && left != null)
                        Row(
                          children: [
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  s.formatClock(left),
                                  style: const TextStyle(
                                    color: Color(0xFFF3CF7A),
                                    fontWeight: FontWeight.w900,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ),
                            if (freeSpeedup) ...[
                              const SizedBox(width: 4),
                              const _FreeSpeedupMark(),
                            ],
                          ],
                        ),
                    ],
                  ),
                ),
                if (!locked && action != null) ...[
                  const SizedBox(width: 4),
                  GestureDetector(
                    key: Key('builder_speedup_$index'),
                    onTap: () => onTap(action),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF4CA957), Color(0xFF2D7536)],
                        ),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: const Color(0xFFBFF0C4), width: 0.8),
                      ),
                      child: Text(
                        s.speedupShort,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
      child: Row(
        children: [
          slotCard(
            slotKey: const Key('builder_slot_1'),
            index: 1,
            action: firstAction,
            locked: false,
          ),
          const SizedBox(width: 6),
          slotCard(
            slotKey: const Key('builder_slot_2'),
            index: 2,
            action: secondUnlocked ? secondAction : null,
            locked: !secondUnlocked,
          ),
        ],
      ),
    );
  }
}

class _BottomMenu extends StatelessWidget {
  const _BottomMenu({
    required this.onTap,
    required this.badges,
    this.spotlightHint,
  });

  final void Function(String key) onTap;
  final CityBadges badges;
  final String? spotlightHint;

  int _count(String key) => switch (key) {
        'heroes' => badges.heroes,
        'army' => badges.army,
        'alliance' => badges.alliance,
        _ => 0,
      };

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    const items = [
      ('heroes', Icons.military_tech, 'heroes', Color(0xFFB3741A)),
      ('army', Icons.shield, 'army', Color(0xFF9E3328)),
      ('map', Icons.public, 'map', Color(0xFF2D769C)),
      ('alliance', Icons.groups, 'alliance', Color(0xFF3E8347)),
      ('bag', Icons.backpack, 'bag', Color(0xFF7253AD)),
    ];

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 10, 8, 8),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0xF50A131D), Color(0xC20E1824), Color(0x000E1824)],
        ),
        border: Border(
          top: BorderSide(color: Color(0x33D9A441), width: 1),
        ),
      ),
      child: Row(
        children: [
          for (final (key, icon, menuArt, color) in items)
            Expanded(
              child: Center(
                child: GuideSpotlight(
                  active: spotlightHint == key,
                  arrowOnTop: true,
                  child: _RoundButton(
                      icon: icon,
                      menuArt: menuArt,
                      label: s.menu(key),
                      color: color,
                      badge: _count(key),
                      onTap: () => onTap(key),
                      size: 52),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
