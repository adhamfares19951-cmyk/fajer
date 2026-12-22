import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/city_cubit.dart';

Future<void> showAllianceScreen(BuildContext context) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const AllianceScreen(),
      ),
    ),
  );
}

IconData _emblemIcon(String emblem) => switch (emblem) {
      'falcon' => Icons.flutter_dash,
      'castle' => Icons.castle,
      'sword' => Icons.military_tech,
      'palm' => Icons.park,
      'star' => Icons.auto_awesome,
      _ => Icons.nightlight_round,
    };

class AllianceScreen extends StatefulWidget {
  const AllianceScreen({super.key});

  @override
  State<AllianceScreen> createState() => _AllianceScreenState();
}

class _AllianceScreenState extends State<AllianceScreen> {
  Map<String, dynamic>? _detail;
  List<Map<String, dynamic>> _directory = [];
  Map<String, dynamic> _rules = const {};
  bool _loading = true;

  // Create form state
  final _searchCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _tagCtrl = TextEditingController();
  String _emblem = 'crescent';
  String _joinMode = 'open';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _nameCtrl.dispose();
    _tagCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({String? query}) async {
    setState(() => _loading = true);
    try {
      final cubit = context.read<CityCubit>();
      final mine = await cubit.fetchMyAlliance();
      if (!mounted) return;
      if (mine != null) {
        setState(() {
          _detail = mine;
          _loading = false;
        });
      } else {
        final dir = await cubit.fetchAlliances(q: query);
        if (!mounted) return;
        setState(() {
          _detail = null;
          _directory = ((dir['alliances'] as List?) ?? const [])
              .map((e) => e as Map<String, dynamic>)
              .toList();
          _rules = (dir['rules'] as Map<String, dynamic>?) ?? const {};
          _loading = false;
        });
      }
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
      child: _loading
          ? Scaffold(
              backgroundColor: const Color(0xFF0E1621),
              appBar: AppBar(
                backgroundColor: AppTheme.panel,
                title: Text(s.allianceTitle),
              ),
              body: const Center(
                child: CircularProgressIndicator(color: AppTheme.gold),
              ),
            )
          : (_detail == null ? _buildNoAlliance(context) : _buildMemberView(context)),
    );
  }

  Widget _buildNoAlliance(BuildContext context) {
    final s = AppStrings.of(context);
    final emblems = ((_rules['emblems'] as List?) ??
            const ['crescent', 'falcon', 'castle', 'sword', 'palm', 'star'])
        .map((e) => e.toString())
        .toList();
    final costDinar = (_rules['create_cost_dinar'] as num?)?.toInt() ?? 500;

    return DefaultTabController(
      length: 2,
      child: GameScreenScaffold(
        bgKey: 'alliance',
        scrimOpacity: 0.32,
        useSafeArea: false,
        appBar: AppBar(
          backgroundColor: AppTheme.panel,
          foregroundColor: AppTheme.ivory,
          title: Text(s.allianceTitle, style: const TextStyle(color: AppTheme.gold)),
          bottom: TabBar(
            indicatorColor: AppTheme.gold,
            labelColor: AppTheme.gold,
            unselectedLabelColor: AppTheme.sand,
            tabs: [
              Tab(text: s.allianceBrowse),
              Tab(text: s.allianceCreate),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Browse & Search tab
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          decoration: InputDecoration(
                            hintText: '${s.allianceName} / ${s.allianceTag}',
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                          onSubmitted: (q) => _load(query: q),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: AppTheme.gold,
                          foregroundColor: const Color(0xFF1A140B),
                        ),
                        icon: const Icon(Icons.search),
                        onPressed: () => _load(query: _searchCtrl.text),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _directory.isEmpty
                      ? Center(
                          child: Text(
                            s.noAlliancesFound,
                            style: const TextStyle(color: AppTheme.sand),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: _directory.length,
                          itemBuilder: (_, i) {
                            final a = _directory[i];
                            final open = a['join_mode'] == 'open';
                            final requested = a['requested'] == true;
                            return Card(
                              color: AppTheme.panel,
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFF223347),
                                  child: Icon(
                                    _emblemIcon((a['emblem'] as String?) ?? 'crescent'),
                                    color: AppTheme.gold,
                                  ),
                                ),
                                title: Text(
                                  '[${a['tag']}] ${a['name']}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.ivory,
                                  ),
                                ),
                                subtitle: Text(
                                  '${s.power}: ${a['power']} · ${a['members_count']}/${a['max_members']} · ${open ? s.joinOpen : s.joinApproval}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.sand,
                                  ),
                                ),
                                trailing: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: requested
                                        ? Colors.white24
                                        : AppTheme.gold,
                                    foregroundColor: requested
                                        ? AppTheme.sand
                                        : const Color(0xFF1A140B),
                                  ),
                                  onPressed: requested
                                      ? null
                                      : () async {
                                          final res = await context
                                              .read<CityCubit>()
                                              .joinAlliance((a['id'] as num).toInt());
                                          if (!mounted || res == null) return;
                                          if (res.detail != null) {
                                            setState(() => _detail = res.detail);
                                          } else {
                                            _load(query: _searchCtrl.text);
                                          }
                                        },
                                  child: Text(
                                    requested
                                        ? s.requestSent
                                        : (open ? s.joinNow : s.requestJoin),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
            // Create Alliance tab (costs dinar, not gold)
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _nameCtrl,
                    maxLength: 40,
                    decoration: InputDecoration(
                      labelText: s.allianceName,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _tagCtrl,
                    maxLength: 3,
                    decoration: InputDecoration(
                      labelText: s.allianceTag,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.allianceEmblem,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.sand,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final e in emblems)
                        ChoiceChip(
                          avatar: Icon(_emblemIcon(e), size: 18, color: AppTheme.gold),
                          label: Text(e),
                          selected: _emblem == e,
                          onSelected: (_) => setState(() => _emblem = e),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    s.allianceJoinMode,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.sand,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(s.joinOpen),
                        selected: _joinMode == 'open',
                        onSelected: (_) => setState(() => _joinMode = 'open'),
                      ),
                      ChoiceChip(
                        label: Text(s.joinApproval),
                        selected: _joinMode == 'approval',
                        onSelected: (_) => setState(() => _joinMode = 'approval'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.gold,
                      foregroundColor: const Color(0xFF1A140B),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.flag),
                    label: Text(
                      '${s.allianceCreate} · $costDinar ${s.resource('dinar')}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    onPressed: () async {
                      final detail =
                          await context.read<CityCubit>().createAlliance(
                                name: _nameCtrl.text,
                                tag: _tagCtrl.text,
                                emblem: _emblem,
                                joinMode: _joinMode,
                              );
                      if (!mounted || detail == null) return;
                      setState(() => _detail = detail);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberView(BuildContext context) {
    final s = AppStrings.of(context);
    final d = _detail!;
    final myRank = (d['my_rank'] as num?)?.toInt() ?? 1;
    final myHonor = (d['my_honor'] as num?)?.toInt() ?? 0;

    return DefaultTabController(
      length: 4,
      child: GameScreenScaffold(
        bgKey: 'alliance',
        scrimOpacity: 0.32,
        useSafeArea: false,
        appBar: AppBar(
          backgroundColor: AppTheme.panel,
          foregroundColor: AppTheme.ivory,
          title: Row(
            children: [
              Icon(
                _emblemIcon((d['emblem'] as String?) ?? 'crescent'),
                color: AppTheme.gold,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '[${d['tag']}] ${d['name']}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.gold,
                      ),
                    ),
                    Text(
                      'R$myRank · ${s.honorPoints}: $myHonor',
                      style: const TextStyle(fontSize: 11, color: AppTheme.sand),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () => _load(),
            ),
            IconButton(
              tooltip: s.leaveAlliance,
              icon: const Icon(Icons.exit_to_app, color: Color(0xFFE06D6D)),
              onPressed: () async {
                final ok = await context.read<CityCubit>().leaveAlliance();
                if (!mounted || !ok) return;
                _load();
              },
            ),
          ],
          bottom: TabBar(
            indicatorColor: AppTheme.gold,
            labelColor: AppTheme.gold,
            unselectedLabelColor: AppTheme.sand,
            tabs: [
              Tab(text: s.tabMembers),
              Tab(text: s.tabHelp),
              Tab(text: s.tabAllianceTech),
              Tab(text: s.tabAllianceShop),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildMembersTab(context, d, myRank),
            _buildHelpTab(context, d),
            _buildTechTab(context, d),
            _buildShopTab(context, d, myHonor),
          ],
        ),
      ),
    );
  }

  Widget _buildMembersTab(BuildContext context, Map<String, dynamic> d, int myRank) {
    final s = AppStrings.of(context);
    final members = ((d['members'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final requests = ((d['requests'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final events = ((d['events'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (requests.isNotEmpty) ...[
          Text(
            s.pendingRequests,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppTheme.gold,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          for (final r in requests)
            Card(
              color: const Color(0xFF1D2938),
              child: ListTile(
                title: Text('${r['city_name']} (${s.power}: ${r['power']})'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: s.approve,
                      icon: const Icon(Icons.check_circle, color: Color(0xFF6BC47D)),
                      onPressed: () async {
                        final res = await context
                            .read<CityCubit>()
                            .respondAllianceRequest((r['id'] as num).toInt(),
                                approve: true);
                        if (mounted && res != null) setState(() => _detail = res);
                      },
                    ),
                    IconButton(
                      tooltip: s.reject,
                      icon: const Icon(Icons.cancel, color: Color(0xFFE06D6D)),
                      onPressed: () async {
                        final res = await context
                            .read<CityCubit>()
                            .respondAllianceRequest((r['id'] as num).toInt(),
                                approve: false);
                        if (mounted && res != null) setState(() => _detail = res);
                      },
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
        ],
        Text(
          '${s.tabMembers} (${members.length}/${d['max_members'] ?? 50})',
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: AppTheme.gold,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 6),
        for (final m in members)
          Card(
            color: AppTheme.panel,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: (m['rank'] == 5)
                    ? const Color(0xFF5A4010)
                    : const Color(0xFF223347),
                child: Text(
                  'R${m['rank']}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: AppTheme.gold,
                    fontSize: 13,
                  ),
                ),
              ),
              title: Text(
                '${m['city_name']}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${s.power}: ${m['power']} · ${s.honorPoints}: ${m['honor_points']}',
                style: const TextStyle(fontSize: 12, color: AppTheme.sand),
              ),
              trailing: (m['is_me'] == true || myRank < 4 || myRank <= ((m['rank'] as num?)?.toInt() ?? 1))
                  ? null
                  : PopupMenuButton<String>(
                      color: AppTheme.panel,
                      onSelected: (action) async {
                        final cubit = context.read<CityCubit>();
                        final mid = (m['id'] as num).toInt();
                        Map<String, dynamic>? updated;
                        if (action == 'r4') {
                          updated = await cubit.setAllianceMemberRank(mid, 4);
                        } else if (action == 'r1') {
                          updated = await cubit.setAllianceMemberRank(mid, 1);
                        } else if (action == 'transfer') {
                          updated = await cubit.transferAllianceLeadership(mid);
                        } else if (action == 'kick') {
                          updated = await cubit.kickAllianceMember(mid);
                        }
                        if (mounted && updated != null) {
                          setState(() => _detail = updated);
                        }
                      },
                      itemBuilder: (_) => [
                        if (myRank == 5 && (m['rank'] as num).toInt() < 4)
                          PopupMenuItem(value: 'r4', child: Text(s.promoteR4)),
                        if (myRank == 5 && (m['rank'] as num).toInt() > 1)
                          PopupMenuItem(value: 'r1', child: Text(s.demoteR1)),
                        if (myRank == 5)
                          PopupMenuItem(
                              value: 'transfer', child: Text(s.transferLeader)),
                        PopupMenuItem(
                          value: 'kick',
                          child: Text(s.kick,
                              style: const TextStyle(color: Color(0xFFE06D6D))),
                        ),
                      ],
                    ),
            ),
          ),
        const SizedBox(height: 14),
        Text(
          s.recentEvents,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: AppTheme.gold,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 6),
        for (final ev in events)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              '• ${ev['actor_name']} — ${s.allianceEventLabel((ev['type'] as String?) ?? 'joined')}',
              style: const TextStyle(fontSize: 12, color: AppTheme.sand),
            ),
          ),
      ],
    );
  }

  Widget _buildHelpTab(BuildContext context, Map<String, dynamic> d) {
    final s = AppStrings.of(context);
    final helps = ((d['helps'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final anyHelpable = helps.any((h) => h['can_help'] == true);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.gold,
                foregroundColor: const Color(0xFF1A140B),
              ),
              icon: const Icon(Icons.volunteer_activism),
              label: Text(
                s.helpAll,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              onPressed: anyHelpable
                  ? () async {
                      final res =
                          await context.read<CityCubit>().helpAllAllianceActions();
                      if (mounted && res != null) setState(() => _detail = res);
                    }
                  : null,
            ),
          ),
        ),
        Expanded(
          child: helps.isEmpty
              ? Center(
                  child: Text(
                    s.noHelpsNow,
                    style: const TextStyle(color: AppTheme.sand),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: helps.length,
                  itemBuilder: (_, i) {
                    final h = helps[i];
                    final canHelp = h['can_help'] == true;
                    return Card(
                      color: AppTheme.panel,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text('${h['city_name']} · ${h['label_key']}'),
                        subtitle: Text(
                          '${h['helps']} / ${h['max_helps']}',
                          style: const TextStyle(color: AppTheme.sand),
                        ),
                        trailing: FilledButton(
                          onPressed: canHelp
                              ? () async {
                                  final res = await context
                                      .read<CityCubit>()
                                      .helpAllianceAction(
                                          (h['id'] as num).toInt());
                                  if (mounted && res != null) {
                                    setState(() => _detail = res);
                                  }
                                }
                              : null,
                          child: Text(s.helpOne),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildTechTab(BuildContext context, Map<String, dynamic> d) {
    final s = AppStrings.of(context);
    final techs = ((d['techs'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final donations = (d['donations'] as Map<String, dynamic>?) ?? const {};
    final used = (d['donations_today'] as num?)?.toInt() ?? 0;
    final cap = (d['daily_donations_cap'] as num?)?.toInt() ?? 10;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            s.donationsTodayLabel(used, cap),
            style: const TextStyle(
              color: AppTheme.gold,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        for (final t in techs) ...[
          Card(
            color: AppTheme.panel,
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.allianceTechName((t['key'] as String?) ?? ''),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.gold,
                          ),
                        ),
                      ),
                      Text(
                        '${s.level} ${t['level']} / ${t['max_level']}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (((t['xp_next'] as num?)?.toInt() ?? 0) > 0) ...[
                    LinearProgressIndicator(
                      value: (((t['xp'] as num?)?.toDouble() ?? 0) /
                              ((t['xp_next'] as num?)?.toDouble() ?? 1))
                          .clamp(0.0, 1.0),
                      color: AppTheme.gold,
                      backgroundColor: Colors.white12,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'XP ${t['xp']} / ${t['xp_next']}',
                      style: const TextStyle(fontSize: 11, color: AppTheme.sand),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final entry in donations.entries)
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.ivory,
                              side: const BorderSide(color: AppTheme.gold),
                            ),
                            onPressed: used >= cap
                                ? null
                                : () async {
                                    final res = await context
                                        .read<CityCubit>()
                                        .donateAllianceTech(
                                          techKey: t['key'] as String,
                                          resource: entry.key,
                                        );
                                    if (mounted && res != null) {
                                      setState(() => _detail = res);
                                    }
                                  },
                            child: Text(
                              '${s.donate} ${(entry.value as Map)['amount']} ${s.resource(entry.key)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                  ] else
                    Text(s.maxLevel, style: const TextStyle(color: Color(0xFF6BC47D))),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildShopTab(BuildContext context, Map<String, dynamic> d, int myHonor) {
    final s = AppStrings.of(context);
    final shop = ((d['shop'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            '${s.honorPoints}: $myHonor',
            style: const TextStyle(
              color: AppTheme.gold,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        for (final item in shop) ...[
          Builder(builder: (_) {
            final cost = (item['honor'] as num?)?.toInt() ?? 0;
            final cap = (item['weekly_cap'] as num?)?.toInt();
            final bought = (item['weekly_bought'] as num?)?.toInt() ?? 0;
            final maxed = cap != null && bought >= cap;
            final canBuy = myHonor >= cost && !maxed;

            return Card(
              color: AppTheme.panel,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  s.allianceShopName((item['key'] as String?) ?? ''),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  cap != null
                      ? '$cost ${s.honorPoints} · ($bought/$cap)'
                      : '$cost ${s.honorPoints}',
                  style: const TextStyle(color: AppTheme.sand, fontSize: 12),
                ),
                trailing: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.gold,
                    foregroundColor: const Color(0xFF1A140B),
                  ),
                  onPressed: canBuy
                      ? () async {
                          final res = await context
                              .read<CityCubit>()
                              .buyAllianceShopItem(item['key'] as String);
                          if (mounted && res != null) {
                            setState(() => _detail = res);
                          }
                        }
                      : null,
                  child: Text(s.buy),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}
