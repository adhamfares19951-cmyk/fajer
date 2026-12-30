import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/city_cubit.dart';
import '../data/city_destination.dart';
import '../data/guide_step.dart';
import '../data/reward.dart';
import 'guide_spotlight.dart';
import 'requirement_line.dart';
import 'reward_dialog.dart';

enum EventsTab { daily, starter, signIn, titles, calendar }

Future<void> showEventsScreen(
  BuildContext context, {
  EventsTab initialTab = EventsTab.daily,
}) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: EventsScreen(initialTab: initialTab),
      ),
    ),
  );
}

class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key, this.initialTab = EventsTab.daily});

  final EventsTab initialTab;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await context.read<CityCubit>().fetchEvents();
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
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
      child: DefaultTabController(
        length: 5,
        initialIndex: widget.initialTab.index,
        child: GameScreenScaffold(
          bgKey: 'events',
          scrimOpacity: 0.32,
          useSafeArea: false,
          appBar: AppBar(
            backgroundColor: AppTheme.panel,
            foregroundColor: AppTheme.ivory,
            titleSpacing: 0,
            centerTitle: true,
            title: GameTitleRibbon(title: s.eventsTitle),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _load,
              ),
            ],
            bottom: GameTabBar(
              items: [
                (s.tabDaily, Icons.checklist),
                (s.tabStarter, Icons.flag),
                (s.tabSignIn, Icons.card_giftcard),
                (s.tabTitles, Icons.workspace_premium),
                (s.tabCalendar, Icons.calendar_month),
              ],
            ),
          ),
          body: _loading || _data == null
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.gold),
                )
              : TabBarView(
                  children: [
                    _buildDailyTab(context, _data!),
                    _buildStarterTab(context),
                    _buildSignInTab(context, _data!),
                    _buildAchievementsTitlesTab(context, _data!),
                    _buildCalendarTab(context, _data!),
                  ],
                ),
        ),
      ),
    );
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

  Widget _buildStarterTab(BuildContext context) {
    final s = AppStrings.of(context);
    final cityState = context.watch<CityCubit>().state;
    final tut = cityState.city?.tutorial ?? const <String, dynamic>{};
    final currentDay = (tut['starter_day'] as num?)?.toInt() ?? 1;
    final rawQuests = (tut['starter_quests'] as List?) ?? const [];
    final quests =
        rawQuests.map((e) => e as Map<String, dynamic>).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        GamePanel.card(
          child: Row(
            children: [
              const Icon(Icons.flag, color: AppTheme.gold, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.starterTitle,
                  style: const TextStyle(
                    color: AppTheme.gold,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0x33D9A441),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x88D9A441)),
                ),
                child: Text(
                  s.starterDay(currentDay),
                  style: const TextStyle(
                    color: Color(0xFFF3CF7A),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final day in const [1, 2, 3]) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 6, top: 4),
            child: Row(
              children: [
                Text(
                  s.starterDay(day),
                  style: const TextStyle(
                    color: AppTheme.gold,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
                if (day > currentDay) ...[
                  const SizedBox(width: 8),
                  Text(
                    s.starterLockedDay(day),
                    style: const TextStyle(color: AppTheme.sand, fontSize: 11),
                  ),
                ],
              ],
            ),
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
        rewardParts.add('${AppStrings.ltr('+$v')} ${s.resource(res)}');
      }
    }
    final gold = (reward['gold'] as num?)?.toInt() ?? 0;
    if (gold > 0) rewardParts.add('${AppStrings.ltr('+${s.exactAmount(gold)}')} ${s.gold}');
    final seals = (reward['summon_seals'] as num?)?.toInt() ?? 0;
    if (seals > 0) {
      rewardParts.add('${AppStrings.ltr('+$seals')} ${s.summonSealsName}');
    }
    final shards = (reward['universal_shards'] as num?)?.toInt() ?? 0;
    if (shards > 0) {
      rewardParts.add('${AppStrings.ltr('+$shards')} ${s.universalShards}');
    }

    return GamePanel.card(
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
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value:
                        (progress / (target <= 0 ? 1 : target)).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: const Color(0xFF0A121B),
                    color: claimed || ready
                        ? const Color(0xFF63BD69)
                        : AppTheme.gold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${AppStrings.ltr('$progress / $target')} · ${rewardParts.join(' · ')}',
                  style: const TextStyle(color: AppTheme.sand, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (claimed)
            const Icon(Icons.check_circle, color: Color(0xFF63BD69), size: 24)
          else if (ready)
            GameButton(
              label: s.claim,
              variant: GameButtonVariant.green,
              height: 34,
              onTap: busy
                  ? null
                  : () => context.read<CityCubit>().claimStarterQuest(key),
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
            GoButton(to: _starterDestination(hint)),
        ],
      ),
    );
  }

  Widget _buildDailyTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final daily = (data['daily'] as Map<String, dynamic>?) ?? const {};
    final points = (daily['points'] as num?)?.toInt() ?? 0;
    final chests = ((daily['chests'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final quests = ((daily['quests'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    // The guide points at the chest once it opens, and until then at a quest to do.
    final guided =
        GuideStep.waitsAt(context.watch<CityCubit>().state.city, 'tasks');
    final openChest =
        chests.where((c) => c['ready'] == true).firstOrNull?['threshold'];
    final nextQuest = quests
        .where((q) =>
            q['done'] != true &&
            CityDestination.forQuest('${q['key']}') != null)
        .firstOrNull?['key'];

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        GamePanel.card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${data['day']} (${data['kingdom_timezone']})',
                      style:
                          const TextStyle(color: AppTheme.sand, fontSize: 12),
                    ),
                  ),
                  Text(
                    s.pointsLabel(points),
                    style: const TextStyle(
                      color: AppTheme.gold,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              GameProgressBar(
                value: (points / 100.0).clamp(0.0, 1.0),
              ),
              SizedBox(height: guided && openChest != null ? 32 : 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in chests)
                    GuideSpotlight(
                      active: guided &&
                          openChest != null &&
                          c['threshold'] == openChest,
                      circular: false,
                      child: _RewardButton(
                        label: c['claimed'] == true
                            ? '${c['threshold']} ✓'
                            : '${c['threshold']}',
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
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final q in quests)
          GameListCard(
            margin: const EdgeInsets.only(bottom: 8),
            leading: Icon(
              q['done'] == true
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
              color:
                  q['done'] == true ? const Color(0xFF6BC47D) : AppTheme.sand,
            ),
            title: Text(s.dailyQuestName((q['key'] as String?) ?? '')),
            subtitle: Text(
              AppStrings.ltr('${q['current']} / ${q['target']}'),
              style: const TextStyle(color: AppTheme.sand, fontSize: 12),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppStrings.ltr('+${q['points']}'),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: AppTheme.gold,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (q['done'] != true)
                  if (CityDestination.forQuest('${q['key']}')
                      case final to?) ...[
                    const SizedBox(width: 10),
                    GuideSpotlight(
                      active:
                          guided && openChest == null && q['key'] == nextQuest,
                      circular: false,
                      child: GoButton(to: to),
                    ),
                  ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildSignInTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final signIn = (data['sign_in'] as Map<String, dynamic>?) ?? const {};
    final streak = (signIn['streak_day'] as num?)?.toInt() ?? 0;
    final canClaim = signIn['can_claim_today'] == true;
    final nextDay = (signIn['next_day'] as num?)?.toInt() ?? 1;
    final rewards = ((signIn['rewards'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        GameButton(
          label: canClaim ? '${s.claim} · ${s.dayLabel(nextDay)}' : s.claimed,
          icon: Icons.card_giftcard,
          variant: GameButtonVariant.green,
          onTap: canClaim
              ? () async {
                  final updated = await context.read<CityCubit>().claimSignIn();
                  if (mounted && updated != null) {
                    setState(() => _data = updated);
                  }
                }
              : null,
        ),
        const SizedBox(height: 12),
        for (final r in rewards) ...[
          Builder(builder: (_) {
            final dayNum = (r['day'] as num).toInt();
            final claimed = dayNum <= streak;
            final isNext = canClaim && dayNum == nextDay;
            return GameListCard(
              margin: const EdgeInsets.only(bottom: 8),
              highlight: isNext,
              leading: CircleAvatar(
                backgroundColor: claimed
                    ? const Color(0xFF2C5A34)
                    : (isNext ? AppTheme.gold : const Color(0xFF223347)),
                child: Text(
                  '$dayNum',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: isNext ? const Color(0xFF1A140B) : AppTheme.ivory,
                  ),
                ),
              ),
              title: Text(
                s.dayLabel(dayNum),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                _summarizeReward(s, (r['reward'] as Map?) ?? const {}),
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
              trailing: claimed
                  ? const Icon(Icons.check_circle, color: Color(0xFF6BC47D))
                  : null,
            );
          }),
        ],
      ],
    );
  }

  Widget _buildAchievementsTitlesTab(
    BuildContext context,
    Map<String, dynamic> data,
  ) {
    final s = AppStrings.of(context);
    final titles = ((data['titles'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final achievements = ((data['achievements'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Center(
          child: GameTitleRibbon(title: s.tabTitles, height: 42),
        ),
        const SizedBox(height: 6),
        for (final t in titles)
          GameListCard(
            margin: const EdgeInsets.only(bottom: 8),
            highlight: t['equipped'] == true,
            leading: Icon(
              t['unlocked'] == true ? Icons.workspace_premium : Icons.lock,
              color: t['unlocked'] == true ? AppTheme.gold : Colors.white38,
            ),
            title: Text(
              s.titleName((t['key'] as String?) ?? ''),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            trailing: t['unlocked'] != true
                ? null
                : (t['equipped'] == true
                    ? GameButton(
                        label: s.unequip,
                        variant: GameButtonVariant.red,
                        height: 38,
                        onTap: () async {
                          final updated =
                              await context.read<CityCubit>().equipTitle(null);
                          if (mounted && updated != null) {
                            setState(() => _data = updated);
                          }
                        },
                      )
                    : GameButton(
                        label: s.equip,
                        variant: GameButtonVariant.green,
                        height: 38,
                        onTap: () async {
                          final updated = await context
                              .read<CityCubit>()
                              .equipTitle(t['key'] as String);
                          if (mounted && updated != null) {
                            setState(() => _data = updated);
                          }
                        },
                      )),
          ),
        const SizedBox(height: 12),
        for (final a in achievements)
          GameListCard(
            margin: const EdgeInsets.only(bottom: 8),
            title: Text(
              s.achievementName((a['key'] as String?) ?? ''),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            subtitle: Text(
              '${AppStrings.ltr('${a['current']} / ${a['target']}')} · ${_summarizeReward(s, (a['reward'] as Map?) ?? const {})}',
              style: const TextStyle(color: AppTheme.sand, fontSize: 12),
            ),
            trailing: a['claimed'] == true
                ? const Icon(Icons.check_circle, color: Color(0xFF6BC47D))
                : GameButton(
                    label: s.claim,
                    variant: GameButtonVariant.green,
                    height: 38,
                    onTap: a['ready'] == true
                        ? () async {
                            final updated = await context
                                .read<CityCubit>()
                                .claimAchievement(a['key'] as String);
                            if (mounted && updated != null) {
                              setState(() => _data = updated);
                            }
                          }
                        : null,
                  ),
          ),
      ],
    );
  }

  Widget _buildCalendarTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final race = (data['weekly_race'] as Map<String, dynamic>?) ?? const {};
    final racePoints = (race['points'] as num?)?.toInt() ?? 0;
    final milestones = ((race['milestones'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final schedule = ((race['schedule'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final seasonal = ((data['seasonal'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        GamePanel.card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: GameTitleRibbon(title: s.raceTitle, height: 42),
              ),
              const SizedBox(height: 4),
              Text(
                '${s.raceDayName((race['today_key'] as String?) ?? '')} · ${s.pointsLabel(racePoints)}',
                style: const TextStyle(color: AppTheme.ivory),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final m in milestones)
                    _RewardButton(
                      label: m['claimed'] == true
                          ? '${m['points']} ✓'
                          : '${m['points']}',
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
              const SizedBox(height: 10),
              for (final d in schedule)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    '${d['is_today'] == true ? '▶ ' : '• '}${s.raceDayName((d['key'] as String?) ?? '')}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: d['is_today'] == true
                          ? FontWeight.w800
                          : FontWeight.normal,
                      color:
                          d['is_today'] == true ? AppTheme.gold : AppTheme.sand,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: GameTitleRibbon(title: s.seasonalTitle, height: 42),
        ),
        const SizedBox(height: 6),
        for (final ev in seasonal)
          GameListCard(
            margin: const EdgeInsets.only(bottom: 8),
            highlight: ev['active'] == true,
            title: Text(
              s.seasonalName((ev['key'] as String?) ?? ''),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${AppStrings.ltr('${ev['starts_at']}')} ${s.arrow} ${AppStrings.ltr('${ev['ends_at']}')} · ${_summarizeReward(s, (ev['daily_gift'] as Map?) ?? const {})}',
              style: const TextStyle(color: AppTheme.sand, fontSize: 12),
            ),
            trailing: ev['active'] == true
                ? GameButton(
                    label: ev['claimed_today'] == true ? s.claimed : s.claim,
                    variant: GameButtonVariant.green,
                    height: 38,
                    onTap: ev['claimed_today'] == true
                        ? null
                        : () async {
                            final updated = await context
                                .read<CityCubit>()
                                .claimSeasonalEvent(ev['key'] as String);
                            if (mounted && updated != null) {
                              setState(() => _data = updated);
                            }
                          },
                  )
                : Text(
                    s.upcomingBadge,
                    style: const TextStyle(color: AppTheme.sand, fontSize: 11),
                  ),
          ),
      ],
    );
  }

  String _summarizeReward(AppStrings s, Map reward) {
    final parts = <String>[];
    final res = reward['resources'];
    if (res is Map) {
      for (final e in res.entries) {
        parts.add('${e.value} ${s.resource(e.key.toString())}');
      }
    }
    if ((reward['materials'] as num?) != null) {
      parts.add(s.materialsCount((reward['materials'] as num).toInt()));
    }
    if ((reward['gems'] as num?) != null) {
      parts.add(s.gemsCount((reward['gems'] as num).toInt()));
    }
    if ((reward['universal_shards'] as num?) != null) {
      parts.add('${reward['universal_shards']} ${s.universalShards}');
    }
    if ((reward['summon_seals'] as num?) != null) {
      parts.add('${reward['summon_seals']} ${s.summonSealsName}');
    }
    if ((reward['gold'] as num?) != null) {
      parts.add('${reward['gold']} ${s.gold}');
    }
    final items = reward['items'];
    if (items is Map) {
      for (final e in items.entries) {
        parts.add('${e.value} ${s.itemName(e.key.toString())}');
      }
    }
    return parts.join(' · ');
  }
}

/// A chest or milestone: claims when ready, otherwise shows what is inside.
class _RewardButton extends StatelessWidget {
  const _RewardButton({
    required this.label,
    required this.reward,
    required this.onClaim,
  });

  final String label;
  final Reward reward;
  final VoidCallback? onClaim;

  @override
  Widget build(BuildContext context) {
    final button = GameButton(
      label: label,
      icon: onClaim == null ? Icons.visibility_outlined : Icons.card_giftcard,
      variant: GameButtonVariant.green,
      height: 38,
      onTap: onClaim,
    );
    if (onClaim != null || reward.isEmpty) return button;
    return Semantics(
      button: true,
      label: '$label · ${AppStrings.of(context).showContents}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showRewardPreview(context, reward),
        child: IgnorePointer(child: button),
      ),
    );
  }
}
