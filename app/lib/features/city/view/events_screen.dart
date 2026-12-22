import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/city_cubit.dart';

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
      listenWhen: (a, b) => b.actionError != null && b.actionError != a.actionError,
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
            title: Text(
              s.eventsTitle,
              style: const TextStyle(
                color: AppTheme.gold,
                fontWeight: FontWeight.w800,
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _load,
              ),
            ],
            bottom: TabBar(
              indicatorColor: AppTheme.gold,
              labelColor: AppTheme.gold,
              unselectedLabelColor: AppTheme.sand,
              tabs: [
                Tab(text: s.tabDaily),
                Tab(text: s.tabSignIn),
                Tab(text: s.tabTitles),
                Tab(text: s.tabCalendar),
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
        Card(
          color: AppTheme.panel,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${data['day']} (${data['kingdom_timezone']})',
                        style: const TextStyle(color: AppTheme.sand, fontSize: 12),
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
                LinearProgressIndicator(
                  value: (points / 100.0).clamp(0.0, 1.0),
                  color: AppTheme.gold,
                  backgroundColor: Colors.white12,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in chests)
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c['claimed'] == true
                              ? Colors.white12
                              : (c['ready'] == true
                                  ? AppTheme.gold
                                  : const Color(0xFF1F2D3D)),
                          foregroundColor: c['ready'] == true
                              ? const Color(0xFF1A140B)
                              : AppTheme.ivory,
                        ),
                        onPressed: c['ready'] == true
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
                        child: Text(
                          c['claimed'] == true
                              ? '${c['threshold']} ✓'
                              : '${c['threshold']}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        for (final q in quests)
          Card(
            color: AppTheme.panel,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(
                q['done'] == true
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                color: q['done'] == true
                    ? const Color(0xFF6BC47D)
                    : AppTheme.sand,
              ),
              title: Text(s.dailyQuestName((q['key'] as String?) ?? '')),
              subtitle: Text(
                '${q['current']} / ${q['target']}',
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
              trailing: Text(
                '+${q['points']}',
                style: const TextStyle(
                  color: AppTheme.gold,
                  fontWeight: FontWeight.w800,
                ),
              ),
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
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.gold,
            foregroundColor: const Color(0xFF1A140B),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          icon: const Icon(Icons.card_giftcard),
          label: Text(
            canClaim ? '${s.claim} · ${s.dayLabel(nextDay)}' : s.claimed,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          onPressed: canClaim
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
            return Card(
              color: isNext ? const Color(0xFF283424) : AppTheme.panel,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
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
              ),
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
        Text(
          s.tabTitles,
          style: const TextStyle(
            color: AppTheme.gold,
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 6),
        for (final t in titles)
          Card(
            color: t['equipped'] == true
                ? const Color(0xFF2D2716)
                : AppTheme.panel,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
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
                      ? OutlinedButton(
                          onPressed: () async {
                            final updated = await context
                                .read<CityCubit>()
                                .equipTitle(null);
                            if (mounted && updated != null) {
                              setState(() => _data = updated);
                            }
                          },
                          child: Text(s.unequip),
                        )
                      : FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.gold,
                            foregroundColor: const Color(0xFF1A140B),
                          ),
                          onPressed: () async {
                            final updated = await context
                                .read<CityCubit>()
                                .equipTitle(t['key'] as String);
                            if (mounted && updated != null) {
                              setState(() => _data = updated);
                            }
                          },
                          child: Text(s.equip),
                        )),
            ),
          ),
        const SizedBox(height: 12),
        for (final a in achievements)
          Card(
            color: AppTheme.panel,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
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
                  : FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.gold,
                        foregroundColor: const Color(0xFF1A140B),
                      ),
                      onPressed: a['ready'] == true
                          ? () async {
                              final updated = await context
                                  .read<CityCubit>()
                                  .claimAchievement(a['key'] as String);
                              if (mounted && updated != null) {
                                setState(() => _data = updated);
                              }
                            }
                          : null,
                      child: Text(s.claim),
                    ),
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
        Card(
          color: AppTheme.panel,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.raceTitle,
                  style: const TextStyle(
                    color: AppTheme.gold,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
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
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: m['claimed'] == true
                              ? Colors.white12
                              : (m['ready'] == true
                                  ? AppTheme.gold
                                  : const Color(0xFF1F2D3D)),
                          foregroundColor: m['ready'] == true
                              ? const Color(0xFF1A140B)
                              : AppTheme.ivory,
                        ),
                        onPressed: m['ready'] == true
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
                        child: Text(
                          m['claimed'] == true
                              ? '${m['points']} ✓'
                              : '${m['points']}',
                        ),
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
                        color: d['is_today'] == true
                            ? AppTheme.gold
                            : AppTheme.sand,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          s.seasonalTitle,
          style: const TextStyle(
            color: AppTheme.gold,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        for (final ev in seasonal)
          Card(
            color: ev['active'] == true
                ? const Color(0xFF223322)
                : AppTheme.panel,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(
                s.seasonalName((ev['key'] as String?) ?? ''),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${ev['starts_at']} → ${ev['ends_at']} · ${_summarizeReward(s, (ev['daily_gift'] as Map?) ?? const {})}',
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
              trailing: ev['active'] == true
                  ? FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.gold,
                        foregroundColor: const Color(0xFF1A140B),
                      ),
                      onPressed: ev['claimed_today'] == true
                          ? null
                          : () async {
                              final updated = await context
                                  .read<CityCubit>()
                                  .claimSeasonalEvent(ev['key'] as String);
                              if (mounted && updated != null) {
                                setState(() => _data = updated);
                              }
                            },
                      child: Text(
                        ev['claimed_today'] == true ? s.claimed : s.claim,
                      ),
                    )
                  : Text(
                      s.upcomingBadge,
                      style: const TextStyle(color: AppTheme.sand, fontSize: 11),
                    ),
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
      parts.add('${reward['materials']} ${s.materialsTab}');
    }
    if ((reward['gems'] as num?) != null) {
      parts.add('${reward['gems']} ${s.gemsTab}');
    }
    if ((reward['universal_shards'] as num?) != null) {
      parts.add('${reward['universal_shards']} ${s.universalShards}');
    }
    if ((reward['gold'] as num?) != null) {
      parts.add('${reward['gold']} ${s.gold}');
    }
    return parts.join(' · ');
  }
}
