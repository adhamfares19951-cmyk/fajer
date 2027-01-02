import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../reinforcement/view/reinforcement_screen.dart';
import '../../auth/bloc/auth_cubit.dart';
import '../../onboarding/data/story_storage.dart';
import '../../onboarding/view/loading_screen.dart';
import '../../onboarding/view/story_screen.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/city_badges.dart';
import '../data/city_destination.dart';
import '../data/reward.dart';
import 'alliance_screen.dart';
import 'army_sheet.dart';
import 'city_hud.dart';
import 'city_iso_scene.dart';
import 'city_scene.dart';
import 'emir_forge_screen.dart';
import 'emir_info_screen.dart';
import 'events_screen.dart';
import 'heroes_screen.dart';
import 'inventory_screen.dart';
import 'mail_screen.dart';
import 'next_steps_sheet.dart';
import 'pets_hunt_screen.dart';
import 'power_breakdown_screen.dart';
import 'rankings_screen.dart';
import 'research_sheet.dart';
import 'reward_dialog.dart';
import 'settings_screen.dart';
import 'shop_vip_screen.dart';
import 'slot_sheet.dart';
import 'social_screen.dart';
import 'world_map_screen.dart';

/// The city screen: the whole screen is the city, with the game interface floating on top.
class CityPage extends StatefulWidget {
  const CityPage({super.key});

  @override
  State<CityPage> createState() => _CityPageState();
}

class _CityPageState extends State<CityPage> {
  /// Gifts / tasks / events column: open or folded behind its arrow.
  bool _sideMenuOpen = true;

  /// Height of the bars at the top, measured: the guide makes them taller.
  double? _topInset;
  final _sceneController = CitySceneController();
  bool _askingExit = false;
  bool _storyChecked = false;
  bool _showingStory = false;

  late final StreamSubscription<Reward> _rewards;
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<CityDestination> _destinations;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<CityCubit>();
    _rewards = cubit.rewards.listen((reward) {
      if (mounted) showRewardDialog(context, reward);
    });
    _destinations = cubit.destinations.listen(_goTo);
    _lifecycle = AppLifecycleListener(onRestart: cubit.refreshOnReturn);
  }

  @override
  void dispose() {
    _rewards.cancel();
    _destinations.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  /// Closes whatever is open over the city, then opens the place asked for.
  void _goTo(CityDestination to) {
    if (!mounted) return;
    final state = context.read<CityCubit>().state;
    final city = state.city;
    if (city == null) return;
    Navigator.of(context).popUntil((route) => route.isFirst);

    void openSpot(CitySpot spot) {
      final slot = activeCitySlots
          .where((s) =>
              spot.plot != null ? s.plot == spot.plot : s.type == spot.type)
          .firstOrNull;
      if (slot != null) showSlotSheet(context, slot);
    }

    void openArmy(ArmyTab tab, String needs) =>
        (city.buildingOfType(needs)?.level ?? 0) > 0
            ? showArmySheet(context, initialTab: tab)
            : openSpot(spotFor(city, needs));

    switch (to.place) {
      case CityPlace.building:
        if (to.key == 'any_camp' || to.key == 'barracks') {
          final bestCamp = city.buildings
              .where((b) => City.isCampBuilding(b.type))
              .fold<BuildingInfo?>(
                null,
                (best, b) =>
                    best == null || b.level > best.level ? b : best,
              );
          openSpot(spotFor(city, bestCamp?.type ?? 'infantry_camp'));
        } else {
          openSpot(spotFor(city, to.key));
        }
      case CityPlace.builder:
        if (city.actions.isNotEmpty) {
          final sorted = [...city.actions]
            ..sort((a, b) => a.finishesAt.compareTo(b.finishesAt));
          final slot = _slotOf(city, sorted.first);
          if (slot != null) showSlotSheet(context, slot);
        }
      case CityPlace.upgradeAny:
        openSpot(upgradeSpot(city, state.canAfford));
      case CityPlace.army:
        showArmySheet(context);
      case CityPlace.train:
        openArmy(ArmyTab.train, 'infantry_camp');
      case CityPlace.heal:
        openArmy(ArmyTab.heal, 'hospital');
      case CityPlace.research:
        showResearchSheet(context);
      case CityPlace.heroes:
        showHeroesScreen(context);
      case CityPlace.forge:
        _openEmir(city, EmirForgeTab.forge);
      case CityPlace.inventory:
        _openEmir(city, EmirForgeTab.inventory);
      case CityPlace.map:
        showWorldMapScreen(context);
      case CityPlace.alliance:
        showAllianceScreen(context);
      case CityPlace.quests:
        showEventsScreen(context, initialTab: EventsTab.daily);
      case CityPlace.tutorial:
        if (to.key.isNotEmpty) {
          context.read<CityCubit>().claimTutorialStep(to.key);
        }
    }
  }

  void _openEmir(City city, EmirForgeTab tab) => showEmirForgeScreen(
        context,
        initialTab: tab,
        onCityInfo: () => _showCityInfo(context, city),
      );

  Future<void> _confirmExitGame(BuildContext context) async {
    if (_askingExit) return;
    _askingExit = true;
    try {
      final s = AppStrings.of(context);
      final leave = await confirmAction(
        context,
        title: s.exitGameTitle,
        message: s.exitGameMessage,
        confirmLabel: s.exitGameConfirm,
      );
      if (leave) SystemNavigator.pop();
    } finally {
      _askingExit = false;
    }
  }

  void _maybeCheckOpeningStory(City city) {
    if (_storyChecked) return;
    _storyChecked = true;
    StoryStorage storage;
    try {
      storage = context.read<StoryStorage>();
    } catch (_) {
      storage = const DeviceStoryStorage();
    }
    if (!isBrandNewCityForStory(city)) {
      unawaited(storage.markSeen());
      return;
    }
    unawaited(storage.hasSeen().then((seen) {
      if (!mounted || seen) return;
      setState(() => _showingStory = true);
    }));
  }

  void _finishStory() {
    StoryStorage storage;
    try {
      storage = context.read<StoryStorage>();
    } catch (_) {
      storage = const DeviceStoryStorage();
    }
    unawaited(storage.markSeen());
    if (mounted) setState(() => _showingStory = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_sceneController.closeMenu()) return;
        _confirmExitGame(context);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF465F2A),
        body: BlocConsumer<CityCubit, CityState>(
          listenWhen: (previous, current) {
            final prevQ = previous.city?.rules.builderQueues;
            final nextQ = current.city?.rules.builderQueues;
            return prevQ != null && nextQ != null && prevQ < 2 && nextQ >= 2;
          },
          listener: (context, state) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(AppStrings.of(context).secondBuilderUnlocked),
                  duration: const Duration(seconds: 4),
                ),
              );
          },
          builder: (context, state) {
            final city = state.city;

            if (city == null && state.error != null) {
              return _ErrorView(
                message:
                    s.error(state.error!.code, network: state.error!.isNetwork),
                onRetry: () => context.read<CityCubit>().load(),
              );
            }

            if (city == null) {
              return const GameLoadingScreen();
            }

            _maybeCheckOpeningStory(city);

            if (_showingStory) {
              return OpeningStoryScreen(onFinish: _finishStory);
            }

            return Stack(
              children: [
                Positioned.fill(
                  child: CityScene(
                    state: state,
                    sideMenuOpen: _sideMenuOpen,
                    topInset: _topInset,
                    controller: _sceneController,
                    onTapSlot: (slot) => showSlotSheet(context, slot),
                    onRadialAction: (slot, action) =>
                        _handleRadialAction(context, state, slot, action),
                  ),
                ),
                Positioned.fill(
                  child: CityHud(
                    state: state,
                    sideMenuOpen: _sideMenuOpen,
                    onTopHeight: (height) {
                      if (mounted) setState(() => _topInset = height);
                    },
                    onToggleSideMenu: () =>
                        setState(() => _sideMenuOpen = !_sideMenuOpen),
                    badges: CityBadges.of(
                      city,
                      state.now ?? DateTime.now().toUtc(),
                      state.canAfford,
                    ),
                    onAvatar: () => _openEmir(city, EmirForgeTab.emir),
                    onBuilderTap: (action) {
                      final slot = _slotOf(city, action);
                      if (slot != null) showSlotSheet(context, slot);
                    },
                    onArmyTap: (tab) => showArmySheet(context, initialTab: tab),
                    onResearchTap: () => showResearchSheet(context),
                    onHeroesTap: () => showHeroesScreen(context),
                    onBagTap: () => showInventoryScreen(context),
                    onForgeTap: () => _openEmir(city, EmirForgeTab.forge),
                    onMailTap: () => showMailScreen(context),
                    onSocialTap: () => showSocialScreen(context),
                    onRankingsTap: () => showRankingsScreen(context),
                    onSettingsTap: () => showSettingsScreen(context),
                    onGo: context.read<CityCubit>().goTo,
                    onMapTap: () => showWorldMapScreen(context),
                    onAllianceTap: () => showAllianceScreen(context),
                    onEventsTap: (tab) =>
                        showEventsScreen(context, initialTab: tab),
                    onShopTap: () => showShopVipScreen(context),
                    onTutorialClaim: (stepKey) =>
                        context.read<CityCubit>().claimTutorialStep(stepKey),
                    onTutorialSkip: () =>
                        context.read<CityCubit>().skipTutorial(),
                  ),
                ),
                // Night 3 / stage 5: "what do I do now?" sits under the top bar, out of the way.
                Positioned(
                  right: 10,
                  top: (_topInset ?? 0) + 6,
                  child: TextButton.icon(
                    key: const ValueKey('city_next_steps'),
                    onPressed: () => showNextStepsSheet(context, onGo: _goTo),
                    icon: const Icon(Icons.lightbulb_outline, size: 15),
                    label: Text(
                      AppStrings.of(context).nextStepsTitle,
                      style: const TextStyle(fontSize: 11),
                    ),
                    style: TextButton.styleFrom(
                      backgroundColor: const Color(0xCC17140F),
                      foregroundColor: AppTheme.ivory,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
    );
  }

  Future<void> _handleRadialAction(
    BuildContext context,
    CityState state,
    CitySlot slot,
    String action,
  ) async {
    final city = state.city;
    if (city == null) return;
    final cubit = context.read<CityCubit>();
    final s = AppStrings.of(context);
    switch (action) {
      case 'details':
      case 'upgrade':
      case 'build':
        await showSlotSheet(context, slot);
      case 'train':
        final troopType =
            slot.type != null ? City.troopTypeForCamp(slot.type!) : null;
        await showArmySheet(
          context,
          initialTab: troopType == 'siege' ? ArmyTab.siege : ArmyTab.train,
          initialTroopType: troopType,
        );
      case 'heal':
        await showArmySheet(context, initialTab: ArmyTab.heal);
      case 'research':
        await showResearchSheet(context);
      case 'heroes':
        await showHeroesScreen(context);
      case 'forge':
        _openEmir(city, EmirForgeTab.forge);
      case 'pets':
        await showPetsHuntScreen(context);
      case 'reinforce':
        await showReinforcementScreen(context);
      case 'speedup':
        final b = slot.isPlot
            ? city.buildingOnPlot(slot.plot!)
            : city.buildingOfType(slot.type!);
        final running = b == null ? null : city.actionFor(b.id);
        if (running == null) {
          await showSlotSheet(context, slot);
          return;
        }
        final left = running.leftAt(state.now ?? DateTime.now().toUtc());
        final price = city.rules.speedupPrice(left);
        if (price == 0) {
          await cubit.speedup(running, withGold: false);
        } else if (city.starterSpeedupsFor(left) > 0) {
          await cubit.speedup(running, withGold: false, beginnerFree: true);
        } else {
          final ok = await confirmGoldSpend(
            context,
            what: s.fill('spend_gold_finish',
                '${s.building(b!.type)} ${s.level} ${running.toLevel}'),
            price: price,
            balance: city.gold,
          );
          if (ok && mounted) {
            await cubit.speedup(running, withGold: true);
          }
        }
    }
  }

  CitySlot? _slotOf(City city, BuildAction action) {
    for (final building in city.buildings) {
      if (building.id != action.buildingId) continue;
      for (final slot in activeCitySlots) {
        if (building.plot != null
            ? slot.plot == building.plot
            : slot.type == building.type) {
          return slot;
        }
      }
    }
    return null;
  }

  void _showCityInfo(BuildContext context, City city) {
    final s = AppStrings.of(context);

    Widget fact(String label, String value) => Padding(
          padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                  child: Text(label,
                      style: const TextStyle(color: AppTheme.sand))),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
        );

    showDialog<void>(
      context: context,
      builder: (dialogContext) => Kit2Dialog(
        title: city.name,
        actions: [
          GameButton(
            key: const ValueKey('city_info_power'),
            label: s.powerBreakdown,
            icon: Icons.bar_chart,
            height: 42,
            onTap: () {
              Navigator.of(dialogContext).pop();
              showPowerBreakdownScreen(context);
            },
          ),
          GameButton(
            key: const ValueKey('city_info_emir'),
            label: s.emirInfo,
            icon: Icons.person_pin,
            height: 42,
            onTap: () {
              Navigator.of(dialogContext).pop();
              showEmirInfoScreen(context);
            },
          ),
          GameButton(
            label: s.settingsTitle,
            icon: Icons.settings,
            height: 42,
            onTap: () {
              Navigator.of(dialogContext).pop();
              showSettingsScreen(context);
            },
          ),
          GameButton(
            label: s.logout,
            icon: Icons.logout,
            variant: GameButtonVariant.red,
            height: 42,
            onTap: () async {
              final auth = context.read<AuthCubit>();
              Navigator.of(dialogContext).pop();
              final sure = await confirmAction(
                context,
                title: s.logout,
                message: s.logoutConfirm,
                confirmLabel: s.logout,
              );
              if (sure) await auth.logout();
            },
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            fact(s.kingdom, city.kingdomName),
            fact(s.palaceLevel, '${city.palaceLevel}'),
            fact(s.power, NumberFormat.decimalPattern('en').format(city.power)),
            fact(s.coordinates, AppStrings.coords(city.x, city.y)),
            fact(s.gold, s.exactAmount(city.gold)),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              GameButton(label: s.retry, onTap: onRetry),
            ],
          ),
        ),
      ),
    );
  }
}
