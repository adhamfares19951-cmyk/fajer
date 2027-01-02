import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city_destination.dart';
import '../data/guide_step.dart';
import '../data/reward.dart';
import 'guide_spotlight.dart';
import 'reconnect_reload.dart';
import 'reward_dialog.dart';

enum EventsTab { daily, starter, signIn, titles, calendar }

enum EventsHubTab { running, upcoming, calendar, week }

enum _EventDetailTab { details, milestones, ranking }

/// Opens the appropriate split screen:
/// * `EventsTab.calendar` opens [EventsHubScreen] (Events: Active / Upcoming / Calendar).
/// * `daily`, `starter`, `signIn`, `titles` open [TasksScreen] (Tasks).
Future<void> showEventsScreen(
  BuildContext context, {
  EventsTab initialTab = EventsTab.daily,
}) {
  final cubit = context.read<CityCubit>();
  final Widget target = initialTab == EventsTab.calendar
      ? const EventsHubScreen()
      : TasksScreen(initialTab: initialTab);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: target,
      ),
    ),
  );
}

/// Compatibility entry widget that delegates to [EventsHubScreen] for calendar
/// and [TasksScreen] for daily/starter/sign-in/titles tabs.
class EventsScreen extends StatelessWidget {
  const EventsScreen({super.key, this.initialTab = EventsTab.daily});

  final EventsTab initialTab;

  @override
  Widget build(BuildContext context) {
    if (initialTab == EventsTab.calendar) {
      return const EventsHubScreen();
    }
    return TasksScreen(initialTab: initialTab);
  }
}

Duration _untilNextDayReset(DateTime now) {
  final nextMidnight = DateTime.utc(now.year, now.month, now.day + 1);
  final diff = nextMidnight.difference(now);
  return diff.isNegative ? Duration.zero : diff;
}

CityDestination _starterDestination(String hint) => switch (hint) {
      'palace' => const CityDestination.building('palace'),
      'hospital' => const CityDestination.building('hospital'),
      'army' => CityDestination.train,
      'map' => CityDestination.map,
      'heroes' => CityDestination.heroes,
      'alliance' => CityDestination.alliance,
      'research' => CityDestination.research,
      _ => CityDestination.upgradeAny,
    };

String _questIconAsset(String key) => switch (key) {
      'upgrade_building' || 'build' => GameArt.menu('quests'),
      'start_research' || 'research' => GameArt.researchTech('scholarship'),
      'train_troops' || 'train' => GameArt.menu('army'),
      'alliance_action' || 'alliance_help' => GameArt.menu('alliance'),
      'hero_action' => GameArt.menu('heroes'),
      'map_march' => GameArt.menu('map'),
      'daily_login' => GameArt.menu('gifts'),
      _ => GameArt.eventIcon('challenge'),
    };

String _summarizeReward(AppStrings s, Map reward) {
  final parts = <String>[];
  final res = reward['resources'];
  if (res is Map) {
    for (final e in res.entries) {
      parts.add(s.amountOf(e.value as num, s.resource(e.key.toString())));
    }
  }
  if ((reward['materials'] as num?) != null) {
    parts.add(s.materialsCount((reward['materials'] as num).toInt()));
  }
  if ((reward['gems'] as num?) != null) {
    parts.add(s.gemsCount((reward['gems'] as num).toInt()));
  }
  if ((reward['universal_shards'] as num?) != null) {
    parts.add(s.universalShardsReward(
        (reward['universal_shards'] as num).toInt()));
  }
  if ((reward['summon_seals'] as num?) != null) {
    parts.add(s.sealsReward((reward['summon_seals'] as num).toInt()));
  }
  if ((reward['gold'] as num?) != null) {
    parts.add(s.amountOf(reward['gold'] as num, s.gold));
  }
  final items = reward['items'];
  if (items is Map) {
    for (final e in items.entries) {
      parts.add(s.timesItem(
          s.itemName(e.key.toString()), (e.value as num).toInt()));
    }
  }
  return parts.join(' · ');
}

// ============================================================================
// Screen 25: Events Hub (الأحداث: شغّالة / جاية / التقويم)
// ============================================================================

class EventsHubScreen extends StatefulWidget {
  const EventsHubScreen({super.key, this.initialTab = EventsHubTab.running});

  final EventsHubTab initialTab;

  @override
  State<EventsHubScreen> createState() => _EventsHubScreenState();
}

class _EventsHubScreenState extends State<EventsHubScreen>
    with ReconnectReload {
  @override
  void reloadAfterReconnect() {
    _load();
  }

  late EventsHubTab _tab = widget.initialTab;
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _hasError = false;
  String? _errorCode;
  bool _errorNetwork = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _hasError = false;
    });
    try {
      final res = await context.read<CityCubit>().fetchEvents();
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
        _hasError = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (_data != null) {
        setState(() => _loading = false);
        final s = AppStrings.of(context);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(s.error(e.code, network: e.isNetwork)),
            backgroundColor: const Color(0xFFB33A2E),
          ));
      } else {
        setState(() {
          _loading = false;
          _hasError = true;
          _errorCode = e.code;
          _errorNetwork = e.isNetwork;
        });
      }
    } catch (_) {
      if (!mounted) return;
      if (_data != null) {
        setState(() => _loading = false);
        final s = AppStrings.of(context);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(s.error(null, network: true)),
            backgroundColor: const Color(0xFFB33A2E),
          ));
      } else {
        setState(() {
          _loading = false;
          _hasError = true;
          _errorCode = null;
          _errorNetwork = true;
        });
      }
    }
  }

  void _openEventDetail(_EventDescriptor ev) {
    final cubit = context.read<CityCubit>();
    Navigator.of(context)
        .push<Map<String, dynamic>>(
          MaterialPageRoute<Map<String, dynamic>>(
            builder: (_) => BlocProvider.value(
              value: cubit,
              child: EventDetailScreen(
                eventKey: ev.key,
                initialData: _data ?? const {},
                seasonalEntry: ev.seasonalEntry,
              ),
            ),
          ),
        )
        .then((updated) {
      if (mounted && updated != null) {
        setState(() => _data = updated);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final now = context.watch<CityCubit>().state.now ?? DateTime.now().toUtc();
    final resetLeft = _untilNextDayReset(now);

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
        title: s.eventsScreenTitle,
        trailing: Kit2RoundButton(
          label: s.eventsScreenTitle,
          size: 36,
          onTap: _load,
          child: const Icon(Icons.refresh, size: 18, color: Kit2Colors.title),
        ),
        tabs: Kit2Tabs<EventsHubTab>(
          current: _tab,
          items: [
            (value: EventsHubTab.running, label: s.eventsTabRunning, count: 0),
            (
              value: EventsHubTab.upcoming,
              label: s.eventsTabUpcoming,
              count: 0,
            ),
            (value: EventsHubTab.calendar, label: s.tabCalendar, count: 0),
            (value: EventsHubTab.week, label: s.eventsTabWeek, count: 0),
          ],
          onChanged: (t) => setState(() => _tab = t),
        ),
        body: _data != null
            ? switch (_tab) {
                EventsHubTab.running =>
                  _buildRunning(context, s, _data!, resetLeft),
                EventsHubTab.upcoming => _buildUpcoming(context, s, _data!),
                EventsHubTab.calendar => _buildCalendar(context, s, _data!),
                EventsHubTab.week => const EventWeekPanel(),
              }
            : (_hasError && !_loading)
                ? Kit2LoadError(
                    message: s.error(_errorCode, network: _errorNetwork),
                    onRetry: _load,
                  )
                : const Center(
                    child: CircularProgressIndicator(color: AppTheme.gold),
                  ),
      ),
    );
  }

  Widget _buildRunning(
    BuildContext context,
    AppStrings s,
    Map<String, dynamic> data,
    Duration resetLeft,
  ) {
    final race = (data['weekly_race'] as Map<String, dynamic>?) ?? const {};
    final racePoints = (race['points'] as num?)?.toInt() ?? 0;
    final todayKey = (race['today_key'] as String?) ?? '';
    final raceReady = ((race['milestones'] as List?) ?? const [])
        .whereType<Map>()
        .any((m) => m['ready'] == true);

    final seasonal = ((data['seasonal'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((ev) => ev['active'] == true)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      children: [
        PictureCard(
          picture: GameArt.eventBanner('weekly_race'),
          title: s.raceTitle,
          lines: [
            if (todayKey.isNotEmpty) s.raceDayName(todayKey),
            s.eventMyPoints(racePoints),
          ],
          badge: s.formatClock(resetLeft),
          unread: raceReady,
          onTap: () => _openEventDetail(const _EventDescriptor(key: 'weekly_race')),
        ),
        const SizedBox(height: 10),
        PictureCard(
          picture: GameArt.eventBanner('big_raider'),
          title: s.eventBigRaiderTitle,
          lines: [s.eventBigRaiderSub],
          badge: s.eventOnTheMap,
          onTap: () => _openEventDetail(const _EventDescriptor(key: 'big_raider')),
        ),
        for (final ev in seasonal) ...[
          const SizedBox(height: 10),
          PictureCard(
            picture: GameArt.eventBanner((ev['key'] as String?) ?? ''),
            title: s.seasonalName((ev['key'] as String?) ?? ''),
            lines: [
              '${AppStrings.ltr('${ev['starts_at']}')} · ${AppStrings.ltr('${ev['ends_at']}')}',
              _summarizeReward(s, (ev['daily_gift'] as Map?) ?? const {}),
            ],
            badge: ev['claimed_today'] == true ? s.claimed : s.eventLiveNow,
            unread: ev['claimed_today'] != true,
            onTap: () => _openEventDetail(
              _EventDescriptor(
                key: (ev['key'] as String?) ?? 'ramadan',
                seasonalEntry: ev,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUpcoming(
    BuildContext context,
    AppStrings s,
    Map<String, dynamic> data,
  ) {
    final upcoming = ((data['seasonal'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((ev) => ev['active'] != true)
        .toList();

    if (upcoming.isEmpty) {
      return Kit2Empty(s.eventNoUpcoming);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      children: [
        for (final ev in upcoming) ...[
          PictureCard(
            picture: GameArt.eventBanner((ev['key'] as String?) ?? ''),
            title: s.seasonalName((ev['key'] as String?) ?? ''),
            lines: [
              '${AppStrings.ltr('${ev['starts_at']}')} · ${AppStrings.ltr('${ev['ends_at']}')}',
              _summarizeReward(s, (ev['daily_gift'] as Map?) ?? const {}),
            ],
            badge: s.upcomingBadge,
            onTap: () => _openEventDetail(
              _EventDescriptor(
                key: (ev['key'] as String?) ?? 'ramadan',
                seasonalEntry: ev,
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildCalendar(
    BuildContext context,
    AppStrings s,
    Map<String, dynamic> data,
  ) {
    final race = (data['weekly_race'] as Map<String, dynamic>?) ?? const {};
    final schedule = ((race['schedule'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final seasonal = ((data['seasonal'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      children: [
        Kit2Section(s.raceTitle),
        for (final d in schedule)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _Kit2Box(
              highlight: d['is_today'] == true,
              child: Row(
                children: [
                  Icon(
                    d['is_today'] == true
                        ? Icons.play_arrow_rounded
                        : Icons.calendar_today,
                    size: 18,
                    color: d['is_today'] == true
                        ? Kit2Colors.title
                        : AppTheme.sand,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.raceDayName((d['key'] as String?) ?? ''),
                      style: TextStyle(
                        color: d['is_today'] == true
                            ? Kit2Colors.title
                            : AppTheme.ivory,
                        fontWeight: d['is_today'] == true
                            ? FontWeight.w900
                            : FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  if (d['is_today'] == true)
                    Kit2Chip(s.eventLiveNow, good: true),
                ],
              ),
            ),
          ),
        if (seasonal.isNotEmpty) ...[
          const SizedBox(height: 6),
          Kit2Section(s.seasonalTitle),
          for (final ev in seasonal)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Kit2Box(
                highlight: ev['active'] == true,
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: GameAssetImage(
                        assetPath:
                            GameArt.eventBanner((ev['key'] as String?) ?? ''),
                        width: 54,
                        height: 40,
                        fit: BoxFit.cover,
                        decodeWidth: 80,
                        fallback: const Icon(Icons.celebration,
                            color: Kit2Colors.title),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.seasonalName((ev['key'] as String?) ?? ''),
                            style: const TextStyle(
                              color: AppTheme.ivory,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  AppStrings.ltr('${ev['starts_at']}'),
                                  style: const TextStyle(
                                      color: AppTheme.sand, fontSize: 11.5),
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 4),
                                  child: Icon(Icons.arrow_forward,
                                      size: 12, color: AppTheme.sand),
                                ),
                                Text(
                                  AppStrings.ltr('${ev['ends_at']}'),
                                  style: const TextStyle(
                                      color: AppTheme.sand, fontSize: 11.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Kit2Chip(
                      ev['active'] == true ? s.eventLiveNow : s.upcomingBadge,
                      good: ev['active'] == true ? true : null,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _EventDescriptor {
  const _EventDescriptor({required this.key, this.seasonalEntry});

  final String key;
  final Map<String, dynamic>? seasonalEntry;
}

// ============================================================================
// Screen 26: Unified Event Detail Template (صفحة الحدث الموحدة)
// ============================================================================

class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({
    super.key,
    required this.eventKey,
    required this.initialData,
    this.seasonalEntry,
  });

  final String eventKey;
  final Map<String, dynamic> initialData;
  final Map<String, dynamic>? seasonalEntry;

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen>
    with ReconnectReload {
  @override
  Future<void> reloadAfterReconnect() async {
    try {
      final events = await context.read<CityCubit>().fetchEvents();
      if (mounted) setState(() => _data = events);
    } on ApiException {
      // The page keeps what it has; the message was already shown.
    }
  }

  late Map<String, dynamic> _data = widget.initialData;
  _EventDetailTab _tab = _EventDetailTab.details;

  Map<String, dynamic>? get _seasonal {
    final list = ((_data['seasonal'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>();
    for (final ev in list) {
      if (ev['key'] == widget.eventKey) return ev;
    }
    return widget.seasonalEntry;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final now = context.watch<CityCubit>().state.now ?? DateTime.now().toUtc();
    final resetLeft = _untilNextDayReset(now);
    final isRace = widget.eventKey == 'weekly_race';
    final isRaider = widget.eventKey == 'big_raider';
    final seasonal = _seasonal;

    final race = (_data['weekly_race'] as Map<String, dynamic>?) ?? const {};
    final racePoints = (race['points'] as num?)?.toInt() ?? 0;
    final todayKey = (race['today_key'] as String?) ?? '';
    final todayQuest = (race['today_quest'] as String?) ?? 'upgrade_building';
    final milestones = ((race['milestones'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final rankingRewards = ((race['ranking_rewards'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final hasRanking = isRace && rankingRewards.isNotEmpty;

    final title = isRace
        ? s.raceTitle
        : isRaider
            ? s.eventBigRaiderTitle
            : s.seasonalName(widget.eventKey);
    final subtitle = isRace
        ? (todayKey.isNotEmpty ? s.raceDayName(todayKey) : '')
        : isRaider
            ? s.eventBigRaiderSub
            : (seasonal != null
                ? '${AppStrings.ltr('${seasonal['starts_at']}')} · ${AppStrings.ltr('${seasonal['ends_at']}')}'
                : '');
    final timeBadge = isRace
        ? s.formatClock(resetLeft)
        : isRaider
            ? s.eventOnTheMap
            : (seasonal?['active'] == true ? s.eventLiveNow : s.upcomingBadge);

    // Pinned bottom CTA
    Widget? bottomCta;
    if (isRace) {
      final dest = CityDestination.forQuest(todayQuest) ??
          CityDestination.upgradeAny;
      bottomCta = _BottomActionFrame(
        child: GameButton(
          label: s.goButton,
          variant: GameButtonVariant.green,
          height: 46,
          onTap: () => _goTo(context, dest),
        ),
      );
    } else if (isRaider) {
      bottomCta = _BottomActionFrame(
        child: GameButton(
          label: s.goButton,
          variant: GameButtonVariant.green,
          height: 46,
          onTap: () => _goTo(context, CityDestination.map),
        ),
      );
    } else if (seasonal != null && seasonal['active'] == true) {
      final claimed = seasonal['claimed_today'] == true;
      bottomCta = _BottomActionFrame(
        child: GameButton(
          label: claimed ? s.claimed : s.claim,
          variant: GameButtonVariant.green,
          height: 46,
          enabled: !claimed,
          onTap: () async {
            final updated = await context
                .read<CityCubit>()
                .claimSeasonalEvent(widget.eventKey);
            if (mounted && updated != null) {
              setState(() => _data = updated);
            }
          },
        ),
      );
    }

    final tabs = <Kit2Tab<_EventDetailTab>>[
      (value: _EventDetailTab.details, label: s.eventTabDetails, count: 0),
      if (isRace && milestones.isNotEmpty)
        (
          value: _EventDetailTab.milestones,
          label: s.eventTabMilestones,
          count: milestones.where((m) => m['ready'] == true).length,
        ),
      if (hasRanking)
        (value: _EventDetailTab.ranking, label: s.eventTabRanking, count: 0),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_data);
      },
      child: Kit2Screen(
        title: title,
        tabs: tabs.length > 1
            ? Kit2Tabs<_EventDetailTab>(
                current: _tab,
                items: tabs,
                onChanged: (t) => setState(() => _tab = t),
              )
            : null,
        bottom: bottomCta,
        body: ListView(
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Kit2Banner(
              picture: GameArt.eventBanner(widget.eventKey),
              height: 138,
              children: [
                PositionedDirectional(
                  start: 12,
                  end: 12,
                  bottom: 10,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Kit2Colors.title,
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (subtitle.isNotEmpty)
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.ivory,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Kit2Badge(timeBadge, color: Kit2Colors.title),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: switch (_tab) {
                _EventDetailTab.details => _buildDetailsBody(
                    context,
                    s,
                    isRace: isRace,
                    isRaider: isRaider,
                    racePoints: racePoints,
                    todayKey: todayKey,
                    milestones: milestones,
                    seasonal: seasonal,
                  ),
                _EventDetailTab.milestones =>
                  _buildMilestonesBody(context, s, racePoints, milestones),
                _EventDetailTab.ranking => _buildRankingBody(s, rankingRewards),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailsBody(
    BuildContext context,
    AppStrings s, {
    required bool isRace,
    required bool isRaider,
    required int racePoints,
    required String todayKey,
    required List<Map<String, dynamic>> milestones,
    required Map<String, dynamic>? seasonal,
  }) {
    final maxMilestone = milestones.isEmpty
        ? 100
        : milestones
            .map((m) => (m['points'] as num?)?.toInt() ?? 0)
            .reduce((a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isRace) ...[
          _Kit2Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      s.eventMyPoints(racePoints),
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (todayKey.isNotEmpty)
                      Expanded(
                        child: Text(
                          s.raceDayName(todayKey),
                          textAlign: TextAlign.end,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.sand,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _ChestMilestoneBar(
                  points: racePoints,
                  maxPoints: maxMilestone <= 0 ? 1 : maxMilestone,
                  chests: [
                    for (final m in milestones)
                      _MilestoneChest(
                        threshold: (m['points'] as num?)?.toInt() ?? 0,
                        ready: m['ready'] == true,
                        claimed: m['claimed'] == true,
                        reward: Reward.fromJson(m['reward']),
                        onClaim: m['ready'] == true
                            ? () async {
                                final updated = await context
                                    .read<CityCubit>()
                                    .claimRaceMilestone(
                                        (m['points'] as num).toInt());
                                if (mounted && updated != null) {
                                  setState(() => _data = updated);
                                }
                              }
                            : null,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        // How to earn points (max 3 concise lines)
        Kit2Section(s.eventHowToEarn),
        _Kit2Box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isRace) ...[
                Text(
                  s.eventRaceHow1,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  s.eventRaceHow2,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.sand, fontSize: 12),
                ),
              ] else if (isRaider)
                Text(
                  s.eventBigRaiderHow,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 13),
                )
              else
                Text(
                  s.eventSeasonalHow,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 13),
                ),
            ],
          ),
        ),
        if (seasonal != null) ...[
          const SizedBox(height: 10),
          Kit2Section(s.eventDailyGift),
          _Kit2Box(
            child: RewardLines(
              reward: Reward.fromJson(seasonal['daily_gift']),
              columns: 3,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMilestonesBody(
    BuildContext context,
    AppStrings s,
    int racePoints,
    List<Map<String, dynamic>> milestones,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in milestones)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _Kit2Box(
              highlight: m['ready'] == true,
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 48,
                    child: ItemTile(
                      picture: GameArt.itemPicture('chest_royal_open'),
                      name: s.exactAmount((m['points'] as num?) ?? 0),
                      rarity: m['claimed'] == true
                          ? GameRarity.common
                          : (m['ready'] == true
                              ? GameRarity.legendary
                              : GameRarity.rare),
                      onTap: () => showRewardPreview(
                        context,
                        Reward.fromJson(m['reward']),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.pointsLabel((m['points'] as num?)?.toInt() ?? 0),
                          style: const TextStyle(
                            color: Kit2Colors.title,
                            fontWeight: FontWeight.w900,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          _summarizeReward(
                              s, (m['reward'] as Map?) ?? const {}),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppTheme.sand, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (m['claimed'] == true)
                    const Icon(Icons.check_circle,
                        color: Kit2Colors.mine, size: 24)
                  else
                    SizedBox(
                      width: 84,
                      child: GameButton(
                        label: s.claim,
                        variant: GameButtonVariant.green,
                        height: 36,
                        enabled: m['ready'] == true,
                        onTap: () async {
                          final updated = await context
                              .read<CityCubit>()
                              .claimRaceMilestone((m['points'] as num).toInt());
                          if (mounted && updated != null) {
                            setState(() => _data = updated);
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRankingBody(
    AppStrings s,
    List<Map<String, dynamic>> rankingRewards,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in rankingRewards)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _Kit2Box(
              child: Row(
                children: [
                  Text(
                    '#${r['rank'] ?? ''}',
                    style: const TextStyle(
                      color: Kit2Colors.title,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _summarizeReward(s, (r['reward'] as Map?) ?? const {}),
                      style: const TextStyle(
                          color: AppTheme.ivory, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  void _goTo(BuildContext context, CityDestination destination) {
    context.read<CityCubit>().goTo(destination);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }
}

// ============================================================================
// Screen 27: Tasks (المهام: اليومية / البداية / تسجيل الدخول / الألقاب والإنجازات)
// ============================================================================

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, this.initialTab = EventsTab.daily});

  final EventsTab initialTab;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen>
    with ReconnectReload {
  @override
  void reloadAfterReconnect() {
    _load();
  }

  late EventsTab _tab = widget.initialTab == EventsTab.calendar
      ? EventsTab.daily
      : widget.initialTab;
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _hasError = false;
  String? _errorCode;
  bool _errorNetwork = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _hasError = false;
    });
    try {
      final res = await context.read<CityCubit>().fetchEvents();
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
        _hasError = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (_data != null) {
        setState(() => _loading = false);
        final s = AppStrings.of(context);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(s.error(e.code, network: e.isNetwork)),
            backgroundColor: const Color(0xFFB33A2E),
          ));
      } else {
        setState(() {
          _loading = false;
          _hasError = true;
          _errorCode = e.code;
          _errorNetwork = e.isNetwork;
        });
      }
    } catch (_) {
      if (!mounted) return;
      if (_data != null) {
        setState(() => _loading = false);
        final s = AppStrings.of(context);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(s.error(null, network: true)),
            backgroundColor: const Color(0xFFB33A2E),
          ));
      } else {
        setState(() {
          _loading = false;
          _hasError = true;
          _errorCode = null;
          _errorNetwork = true;
        });
      }
    }
  }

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
      child: Kit2Screen(
        title: s.tasksScreenTitle,
        trailing: Kit2RoundButton(
          label: s.tasksScreenTitle,
          size: 36,
          onTap: _load,
          child: const Icon(Icons.refresh, size: 18, color: Kit2Colors.title),
        ),
        tabs: Kit2Tabs<EventsTab>(
          current: _tab,
          items: [
            (value: EventsTab.daily, label: s.tabDaily, count: 0),
            (value: EventsTab.starter, label: s.tabStarter, count: 0),
            (value: EventsTab.signIn, label: s.tabSignIn, count: 0),
            (value: EventsTab.titles, label: s.tabTitles, count: 0),
          ],
          onChanged: (t) => setState(() => _tab = t),
        ),
        body: _data != null
            ? switch (_tab) {
                EventsTab.daily => _buildDailyTab(context, _data!),
                EventsTab.starter => _buildStarterTab(context),
                EventsTab.signIn => _buildSignInTab(context, _data!),
                EventsTab.titles || EventsTab.calendar =>
                  _buildAchievementsTitlesTab(context, _data!),
              }
            : (_hasError && !_loading)
                ? Kit2LoadError(
                    message: s.error(_errorCode, network: _errorNetwork),
                    onRetry: _load,
                  )
                : const Center(
                    child: CircularProgressIndicator(color: AppTheme.gold),
                  ),
      ),
    );
  }

  Widget _buildDailyTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final cityState = context.watch<CityCubit>().state;
    final now = cityState.now ?? DateTime.now().toUtc();
    final resetLeft = _untilNextDayReset(now);

    final daily = (data['daily'] as Map<String, dynamic>?) ?? const {};
    final points = (daily['points'] as num?)?.toInt() ?? 0;
    final chests = ((daily['chests'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final quests = ((daily['quests'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    final maxChest = chests.isEmpty
        ? 100
        : chests
            .map((c) => (c['threshold'] as num?)?.toInt() ?? 0)
            .reduce((a, b) => a > b ? a : b);

    final guided = GuideStep.waitsAt(cityState.city, 'tasks');
    final openChest =
        chests.where((c) => c['ready'] == true).firstOrNull?['threshold'];
    final nextQuest = quests
        .where((q) =>
            q['done'] != true &&
            CityDestination.forQuest('${q['key']}') != null)
        .firstOrNull?['key'];

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      children: [
        // Top chest milestone bar + reset countdown
        _Kit2Box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.eventResetsIn(resetLeft),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.sand,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    s.pointsLabel(points),
                    style: const TextStyle(
                      color: Kit2Colors.title,
                      fontWeight: FontWeight.w900,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
              SizedBox(height: guided && openChest != null ? 24 : 10),
              _ChestMilestoneBar(
                points: points,
                maxPoints: maxChest <= 0 ? 100 : maxChest,
                guidedThreshold:
                    guided && openChest != null ? (openChest as num).toInt() : null,
                chests: [
                  for (final c in chests)
                    _MilestoneChest(
                      threshold: (c['threshold'] as num?)?.toInt() ?? 0,
                      ready: c['ready'] == true,
                      claimed: c['claimed'] == true,
                      reward: Reward.fromJson(c['reward']),
                      onClaim: c['ready'] == true
                          ? () async {
                              final updated = await context
                                  .read<CityCubit>()
                                  .claimDailyQuestChest(
                                      (c['threshold'] as num).toInt());
                              if (mounted && updated != null) {
                                setState(() => _data = updated);
                              }
                            }
                          : null,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Quest rows: picture, progress bar + points, Go or done
        for (final q in quests)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Builder(
              builder: (context) {
                final key = (q['key'] as String?) ?? '';
                final cur = (q['current'] as num?)?.toInt() ?? 0;
                final target = (q['target'] as num?)?.toInt() ?? 1;
                final pts = (q['points'] as num?)?.toInt() ?? 0;
                final done = q['done'] == true;
                final to = CityDestination.forQuest(key);
                final ratio =
                    target <= 0 ? 1.0 : (cur / target).clamp(0.0, 1.0);

                return _Kit2Box(
                  highlight: done,
                  child: Row(
                    children: [
                      SizedBox.square(
                        dimension: 46,
                        child: ItemTile(
                          picture: _questIconAsset(key),
                          name: s.dailyQuestName(key),
                          rarity: done
                              ? GameRarity.uncommon
                              : GameRarity.rare,
                          fallbackIcon: Icons.checklist,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.dailyQuestName(key),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Kit2Bar(
                              height: 6,
                              parts: [
                                (ratio, done ? Kit2Colors.mine : Kit2Colors.line),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Text(
                                  AppStrings.ltr(
                            '${s.exactAmount(cur)} / ${s.exactAmount(target)}'),
                                  style: const TextStyle(
                                    color: AppTheme.sand,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  AppStrings.ltr('+$pts'),
                                  style: const TextStyle(
                                    color: Kit2Colors.title,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (done)
                        const Icon(Icons.check_circle,
                            color: Kit2Colors.mine, size: 24)
                      else if (to != null)
                        GuideSpotlight(
                          active: guided && openChest == null && key == nextQuest,
                          circular: false,
                          child: _TaskGoButton(to: to),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildStarterTab(BuildContext context) {
    final s = AppStrings.of(context);
    final cityState = context.watch<CityCubit>().state;
    final tut = cityState.city?.tutorial ?? const <String, dynamic>{};
    final currentDay = (tut['starter_day'] as num?)?.toInt() ?? 1;
    final rawQuests = (tut['starter_quests'] as List?) ?? const [];
    final quests =
        rawQuests.map((e) => e as Map<String, dynamic>).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      children: [
        _Kit2Box(
          child: Row(
            children: [
              const Icon(Icons.flag, color: Kit2Colors.title, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.starterTitle,
                  style: const TextStyle(
                    color: Kit2Colors.title,
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                  ),
                ),
              ),
              Kit2Chip(s.starterDay(currentDay)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final day in const [1, 2, 3]) ...[
          Row(
            children: [
              Expanded(child: Kit2Section(s.starterDay(day))),
              if (day > currentDay)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 6),
                  child: Text(
                    s.starterLockedDay(day),
                    style: const TextStyle(color: AppTheme.sand, fontSize: 11),
                  ),
                ),
            ],
          ),
          for (final q
              in quests.where((e) => (e['day'] as num?)?.toInt() == day))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildStarterQuestCard(context, s, q, cityState.busy),
            ),
        ],
      ],
    );
  }

  Widget _buildStarterQuestCard(
    BuildContext context,
    AppStrings s,
    Map<String, dynamic> q,
    bool busy,
  ) {
    final key = (q['key'] as String?) ?? '';
    final day = (q['day'] as num?)?.toInt() ?? 1;
    final unlocked = (q['unlocked'] as bool?) ?? false;
    final progress = (q['progress'] as num?)?.toInt() ?? 0;
    final target = (q['target'] as num?)?.toInt() ?? 1;
    final claimed = (q['claimed'] as bool?) ?? false;
    final ready = (q['ready'] as bool?) ?? false;
    final hint = (q['target_hint'] as String?) ?? 'upgrade_any';
    final reward = (q['reward'] as Map<String, dynamic>?) ?? const {};

    final rewardParts = <String>[];
    for (final res in const ['wheat', 'wood', 'stone', 'dinar', 'iron']) {
      final v = (reward[res] as num?)?.toInt() ?? 0;
      if (v > 0) {
        rewardParts.add(s.amountOf(v, s.resource(res)));
      }
    }
    final gold = (reward['gold'] as num?)?.toInt() ?? 0;
    if (gold > 0) {
      rewardParts.add(s.amountOf(gold, s.gold));
    }
    final seals = (reward['summon_seals'] as num?)?.toInt() ?? 0;
    if (seals > 0) {
      rewardParts.add(s.sealsReward(seals));
    }
    final shards = (reward['universal_shards'] as num?)?.toInt() ?? 0;
    if (shards > 0) {
      rewardParts.add(s.universalShardsReward(shards));
    }

    final ratio = (progress / (target <= 0 ? 1 : target)).clamp(0.0, 1.0);

    return _Kit2Box(
      highlight: ready,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.starterQuestTitle(key),
                  style: TextStyle(
                    color: unlocked ? AppTheme.ivory : AppTheme.sand,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 5),
                Kit2Bar(
                  height: 6,
                  parts: [
                    (ratio, claimed || ready ? Kit2Colors.mine : Kit2Colors.line),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${AppStrings.ltr('${s.exactAmount(progress)} / ${s.exactAmount(target)}')} · ${rewardParts.join(' · ')}',
                  style: const TextStyle(color: AppTheme.sand, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (claimed)
            const Icon(Icons.check_circle, color: Kit2Colors.mine, size: 24)
          else if (ready)
            SizedBox(
              width: 84,
              child: GameButton(
                label: s.claim,
                variant: GameButtonVariant.gold,
                height: 36,
                enabled: !busy,
                onTap: () => context.read<CityCubit>().claimStarterQuest(key),
              ),
            )
          else if (!unlocked)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, color: AppTheme.sand, size: 18),
                Text(
                  s.starterDay(day),
                  style: const TextStyle(color: AppTheme.sand, fontSize: 10),
                ),
              ],
            )
          else
            _TaskGoButton(to: _starterDestination(hint)),
        ],
      ),
    );
  }

  Widget _buildSignInTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final signIn = (data['sign_in'] as Map<String, dynamic>?) ?? const {};
    final streak = (signIn['streak_day'] as num?)?.toInt() ?? 0;
    final canClaim = signIn['can_claim_today'] == true;
    final nextDay = (signIn['next_day'] as num?)?.toInt() ?? 1;
    final rewards = ((signIn['rewards'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      children: [
        GameButton(
          label: canClaim ? '${s.claim} · ${s.dayLabel(nextDay)}' : s.claimed,
          icon: Icons.card_giftcard,
          variant: GameButtonVariant.gold,
          height: 46,
          enabled: canClaim,
          onTap: () async {
            final updated = await context.read<CityCubit>().claimSignIn();
            if (mounted && updated != null) {
              setState(() => _data = updated);
            }
          },
        ),
        const SizedBox(height: 10),
        for (final r in rewards)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Builder(
              builder: (_) {
                final dayNum = (r['day'] as num).toInt();
                final claimed = dayNum <= streak;
                final isNext = canClaim && dayNum == nextDay;
                return _Kit2Box(
                  highlight: isNext,
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 19,
                        backgroundColor: claimed
                            ? const Color(0xFF2C5A34)
                            : (isNext
                                ? Kit2Colors.line
                                : const Color(0xFF1F2F4E)),
                        child: Text(
                          '$dayNum',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: isNext
                                ? const Color(0xFF1A140B)
                                : AppTheme.ivory,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.dayLabel(dayNum),
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                            Text(
                              _summarizeReward(
                                  s, (r['reward'] as Map?) ?? const {}),
                              style: const TextStyle(
                                  color: AppTheme.sand, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      if (claimed)
                        const Icon(Icons.check_circle,
                            color: Kit2Colors.mine, size: 22),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  /// The small panel a medal opens: its picture, its name and bonus, and the one action
  /// that belongs to it — wear it, take it off, or see what still unlocks it.
  Future<void> _openTitleSheet(
    BuildContext context,
    Map<String, dynamic> title,
    List<Map<String, dynamic>> achievements,
  ) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final key = (title['key'] as String?) ?? '';
    final unlocked = title['unlocked'] == true;
    final equipped = title['equipped'] == true;
    // The achievement that hands out this title, straight from the same response.
    final source = achievements
        .where((a) => (a['title'] as String?) == key)
        .cast<Map<String, dynamic>?>()
        .firstWhere((a) => true, orElse: () => null);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0E1A28),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
            Container(
              width: 92,
              height: 92,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0A121C),
                border: Border.all(
                  color: unlocked ? Kit2Colors.title : const Color(0xFF4F5E72),
                  width: 2,
                ),
              ),
              child: Opacity(
                opacity: unlocked ? 1 : 0.55,
                child: unlocked
                    ? GameAssetImage(
                        assetPath: GameArt.title(key),
                        width: 84,
                        height: 84,
                        decodeWidth: 128,
                        fallback: const Icon(Icons.workspace_premium,
                            color: Kit2Colors.title),
                      )
                    : ColorFiltered(
                        colorFilter: _TitleBadge._grey,
                        child: GameAssetImage(
                          assetPath: GameArt.title(key),
                          width: 84,
                          height: 84,
                          decodeWidth: 128,
                          fallback: const Icon(Icons.lock,
                              color: Colors.white38),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              s.titleName(key),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Kit2Colors.title,
                fontWeight: FontWeight.w900,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 10),
            if (unlocked)
              SizedBox(
                width: double.infinity,
                child: GameButton(
                  label: equipped ? s.unequip : s.equip,
                  variant: equipped
                      ? GameButtonVariant.red
                      : GameButtonVariant.green,
                  height: 42,
                  onTap: () async {
                    final updated = equipped
                        ? await cubit.equipTitle(null)
                        : await cubit.equipTitle(key);
                    if (!context.mounted) return;
                    Navigator.of(sheetContext).pop();
                    if (mounted && updated != null) {
                      setState(() => _data = updated);
                    }
                  },
                ),
              )
            else if (source != null) ...[
              Text(
                s.achievementName((source['key'] as String?) ?? ''),
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: ((source['current'] as num?) ?? 0) /
                      ((source['target'] as num?) ?? 1).clamp(1, 1 << 30),
                  minHeight: 8,
                  backgroundColor: const Color(0xFF0A111A),
                  color: const Color(0xFF4F5E72),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                AppStrings.ltr(
                    '${s.exactAmount((source['current'] as num?) ?? 0)} / ${s.exactAmount((source['target'] as num?) ?? 0)}'),
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
              if (source['ready'] == true) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: GameButton(
                    label: s.claim,
                    variant: GameButtonVariant.gold,
                    height: 42,
                    onTap: () async {
                      final updated = await cubit
                          .claimAchievement((source['key'] as String?) ?? '');
                      if (!context.mounted) return;
                      Navigator.of(sheetContext).pop();
                      if (mounted && updated != null) {
                        setState(() => _data = updated);
                      }
                    },
                  ),
                ),
              ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAchievementsTitlesTab(
    BuildContext context,
    Map<String, dynamic> data,
  ) {
    final s = AppStrings.of(context);
    final titles = ((data['titles'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final achievements = ((data['achievements'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      children: [
        Kit2Section(s.tabTitles),
        TileGrid(
          columns: 3,
          gap: 8,
          children: [
            for (final t in titles)
              _TitleBadge(
                titleKey: (t['key'] as String?) ?? '',
                unlocked: t['unlocked'] == true,
                equipped: t['equipped'] == true,
                // A tap only opens the medal; wearing it is a decision the sheet asks for.
                onTap: () => _openTitleSheet(context, t, achievements),
              ),
          ],
        ),
        const SizedBox(height: 10),

        if (achievements.isNotEmpty) ...[
          const SizedBox(height: 6),
          Kit2Section(s.tasksScreenTitle),
          for (final a in achievements)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Kit2Box(
                highlight: a['ready'] == true,
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 40,
                      child: GameAssetImage(
                        assetPath:
                            GameArt.achievement((a['key'] as String?) ?? ''),
                        width: 40,
                        height: 40,
                        decodeWidth: 64,
                        fallback: const Icon(Icons.emoji_events,
                            color: Kit2Colors.title),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.achievementName((a['key'] as String?) ?? ''),
                            style: const TextStyle(
                              color: AppTheme.ivory,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            '${AppStrings.ltr('${s.exactAmount((a['current'] as num?) ?? 0)} / ${s.exactAmount((a['target'] as num?) ?? 0)}')} · ${_summarizeReward(s, (a['reward'] as Map?) ?? const {})}',
                            style: const TextStyle(
                                color: AppTheme.sand, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (a['claimed'] == true)
                      const Icon(Icons.check_circle,
                          color: Kit2Colors.mine, size: 24)
                    else
                      SizedBox(
                        width: 84,
                        child: GameButton(
                          label: s.claim,
                          variant: GameButtonVariant.gold,
                          height: 36,
                          enabled: a['ready'] == true,
                          onTap: () async {
                            final updated = await context
                                .read<CityCubit>()
                                .claimAchievement(a['key'] as String);
                            if (mounted && updated != null) {
                              setState(() => _data = updated);
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

// ============================================================================
// Shared Kit2 helpers for Events & Tasks
// ============================================================================

class _TaskGoButton extends StatelessWidget {
  const _TaskGoButton({required this.to});

  final CityDestination to;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return SizedBox(
      width: 82,
      child: GameButton(
        label: s.goButton,
        variant: GameButtonVariant.green,
        height: 34,
        onTap: () {
          context.read<CityCubit>().goTo(to);
          Navigator.of(context).popUntil((route) => route.isFirst);
        },
      ),
    );
  }
}

class _MilestoneChest {
  const _MilestoneChest({
    required this.threshold,
    required this.ready,
    required this.claimed,
    required this.reward,
    required this.onClaim,
  });

  final int threshold;
  final bool ready;
  final bool claimed;
  final Reward reward;
  final VoidCallback? onClaim;
}

class _ChestMilestoneBar extends StatelessWidget {
  const _ChestMilestoneBar({
    required this.points,
    required this.maxPoints,
    required this.chests,
    this.guidedThreshold,
  });

  final int points;
  final int maxPoints;
  final List<_MilestoneChest> chests;
  final int? guidedThreshold;

  @override
  Widget build(BuildContext context) {
    final ratio = maxPoints <= 0 ? 0.0 : (points / maxPoints).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (chests.isNotEmpty) ...[
          Row(
            children: [
              for (final c in chests)
                Expanded(
                  child: Center(
                    child: GuideSpotlight(
                      active: guidedThreshold != null &&
                          c.threshold == guidedThreshold,
                      circular: false,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: c.onClaim ??
                            (c.reward.isNotEmpty
                                ? () => showRewardPreview(context, c.reward)
                                : null),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                Opacity(
                                  opacity: c.claimed ? 0.45 : 1.0,
                                  child: SizedBox.square(
                                    dimension: 44,
                                    child: ItemTile(
                                      picture: GameArt.itemPicture(
                                        c.claimed
                                            ? 'chest_royal_open'
                                            : 'chest_small_mixed',
                                      ),
                                      name: '${c.threshold}',
                                      rarity: c.ready
                                          ? GameRarity.legendary
                                          : (c.claimed
                                              ? GameRarity.common
                                              : GameRarity.rare),
                                      selected: c.ready,
                                      fallbackIcon: Icons.card_giftcard,
                                    ),
                                  ),
                                ),
                                if (c.claimed)
                                  const Icon(Icons.check_circle,
                                      color: Kit2Colors.mine, size: 18),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${c.threshold}',
                              style: TextStyle(
                                color: c.ready
                                    ? Kit2Colors.title
                                    : (c.claimed
                                        ? Kit2Colors.mine
                                        : AppTheme.sand),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        Kit2Bar(
          height: 8,
          parts: [(ratio, Kit2Colors.mine)],
        ),
      ],
    );
  }
}

class _Kit2Box extends StatelessWidget {
  const _Kit2Box({required this.child, this.highlight = false});

  final Widget child;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF0E1A28),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: highlight ? Kit2Colors.line : const Color(0x44D9A441),
            width: highlight ? 1.4 : 1,
          ),
        ),
        child: child,
      );
}

class _BottomActionFrame extends StatelessWidget {
  const _BottomActionFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: const BoxDecoration(
          color: Color(0xF50A1220),
          border: Border(top: BorderSide(color: Color(0x44D9A441))),
        ),
        child: child,
      );
}

/// Night 3 / stage 8: seven days from today, today lit, with a tip for tomorrow's race target.
class EventWeekPanel extends StatefulWidget {
  const EventWeekPanel({super.key});

  @override
  State<EventWeekPanel> createState() => _EventWeekPanelState();
}

class _EventWeekPanelState extends State<EventWeekPanel> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<CityCubit>().fetchEventWeek();
      if (!mounted) return;
      setState(() {
        _data = data;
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

  List<Map<String, dynamic>> get _days =>
      ((_data?['days'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  String _weekdayName(AppStrings s, int iso) => s.weekDay(iso);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (_error != null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            s.error(_error!.code, network: _error!.isNetwork),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.sand),
          ),
          TextButton(onPressed: _load, child: Text(s.retry)),
        ],
      );
    }

    final days = _days;
    if (days.isEmpty) {
      return Center(child: Text(s.weekEmpty));
    }

    final tomorrow = days.length > 1 ? days[1] : days.first;
    final tipQuest = (tomorrow['race_quest'] as String?) ?? 'any';

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      children: [
        Kit2Card(
          child: Text(
            s.weekTip(tipQuest, _weekdayName(s, (tomorrow['weekday'] as num?)?.toInt() ?? 1)),
            key: const ValueKey('week_tip'),
            style: const TextStyle(fontSize: 12, color: AppTheme.ivory),
          ),
        ),
        const SizedBox(height: 10),
        for (final day in days)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              key: ValueKey('week_day_${day['date']}'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: (day['today'] as bool? ?? false)
                    ? const Color(0x223F7D46)
                    : Kit2Colors.bottom,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (day['today'] as bool? ?? false)
                      ? Kit2Colors.mine
                      : Kit2Colors.line,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        _weekdayName(s, (day['weekday'] as num?)?.toInt() ?? 1),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Kit2Colors.title,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        AppStrings.ltr((day['date'] as String?) ?? ''),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.sand,
                        ),
                      ),
                      if (day['today'] as bool? ?? false) ...[
                        const SizedBox(width: 8),
                        Kit2Chip(s.weekToday, good: true),
                      ],
                    ],
                  ),
                  if ((day['race_quest'] as String?) != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      s.weekTip((day['race_quest'] as String),
                          _weekdayName(s, (day['weekday'] as num?)?.toInt() ?? 1)),
                      style: const TextStyle(fontSize: 11, color: AppTheme.sand),
                    ),
                  ],
                  for (final ev in ((day['events'] as List?) ?? const [])
                      .whereType<Map>())
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        s.weekEventLine(
                          (ev['state'] as String?) ?? 'running',
                          (ev['key'] as String?) ?? '',
                        ),
                        style:
                            const TextStyle(fontSize: 11, color: AppTheme.ivory),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// One title as a badge in the grid: the medal, its name, and grey while it is locked.
class _TitleBadge extends StatelessWidget {
  const _TitleBadge({
    required this.titleKey,
    required this.unlocked,
    required this.equipped,
    required this.onTap,
  });

  final String titleKey;
  final bool unlocked;
  final bool equipped;
  final VoidCallback onTap;

  /// Drains the colour out of a medal the player has not earned yet.
  static const _grey = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final medal = GameAssetImage(
      assetPath: GameArt.title(titleKey),
      width: 52,
      height: 52,
      decodeWidth: 64,
      fallback: Icon(
        unlocked ? Icons.workspace_premium : Icons.lock,
        color: unlocked ? Kit2Colors.title : Colors.white38,
      ),
    );
    return Semantics(
      button: true,
      label: s.titleName(titleKey),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // A locked medal opens the same panel: it is where the player learns what
        // still has to happen to earn it.
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0A121C),
                border: Border.all(
                  color: equipped
                      ? Kit2Colors.title
                      : unlocked
                          ? const Color(0x55D9A441)
                          : const Color(0x334F5E72),
                  width: equipped ? 2 : 1,
                ),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Opacity(
                      opacity: unlocked ? 1 : 0.55,
                      child: unlocked
                          ? medal
                          : ColorFiltered(colorFilter: _grey, child: medal),
                    ),
                  ),
                  // A locked medal says so on the medal itself, not only in the fallback.
                  if (!unlocked)
                    PositionedDirectional(
                      end: -2,
                      bottom: -2,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Color(0xFF0A121C),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.lock,
                            size: 13, color: Color(0xFFB8C4D6)),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Text(
              s.titleName(titleKey),
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: unlocked ? AppTheme.ivory : AppTheme.sand,
                fontWeight: FontWeight.w800,
                fontSize: 10.5,
              ),
            ),
            if (equipped)
              const Icon(Icons.check_circle, size: 12, color: Kit2Colors.title),
          ],
        ),
      ),
    );
  }
}
