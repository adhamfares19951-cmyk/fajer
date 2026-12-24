import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/city_cubit.dart';
import '../data/city_destination.dart';
import '../data/reward.dart';
import 'requirement_line.dart';
import 'reward_dialog.dart';

enum EventsTab { daily, signIn, titles, calendar }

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
        length: 4,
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
                    _buildSignInTab(context, _data!),
                    _buildAchievementsTitlesTab(context, _data!),
                    _buildCalendarTab(context, _data!),
                  ],
                ),
        ),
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
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in chests)
                    _RewardButton(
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
              '${q['current']} / ${q['target']}',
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
                    GoButton(to: to),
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
              '${a['current']} / ${a['target']} · ${_summarizeReward(s, (a['reward'] as Map?) ?? const {})}',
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
              '${AppStrings.ltr('${ev['starts_at']} → ${ev['ends_at']}')} · ${_summarizeReward(s, (ev['daily_gift'] as Map?) ?? const {})}',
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
