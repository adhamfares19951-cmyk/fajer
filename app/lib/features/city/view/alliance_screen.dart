import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../rally/view/war_screen.dart';
import '../../reinforcement/view/reinforcement_screen.dart';
import '../../reinforcement/view/send_reinforcement_sheet.dart';
import '../bloc/city_cubit.dart';
import 'alliance_chat_screen.dart';
import 'block_player.dart';
import 'player_profile_dialog.dart';
import 'troop_count_field.dart';

/// [replace] takes the place of the screen it is opened from.
Future<void> showAllianceScreen(BuildContext context, {bool replace = false}) {
  final cubit = context.read<CityCubit>();
  final route = MaterialPageRoute<void>(
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: const AllianceScreen(),
    ),
  );
  final navigator = Navigator.of(context);
  return replace
      ? navigator.pushReplacement<void, void>(route)
      : navigator.push(route);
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

  /// Whether the server ever told us which alliance (or none) the player is in.
  bool _known = false;
  String? _loadError;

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
          _known = true;
          _loadError = null;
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
          _known = true;
          _loadError = null;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      final text = e is ApiException
          ? s.error(e.code, network: e.isNetwork)
          : s.error(null, network: true);
      setState(() {
        _loading = false;
        _loadError = text;
      });
      // What was already on screen stays; the player is only told it is not fresh.
      if (_known) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(text),
            backgroundColor: const Color(0xFFB33A2E),
          ));
      }
    }
  }

  Widget _buildLoadError(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: AppBar(
        backgroundColor: AppTheme.panel,
        titleSpacing: 0,
        centerTitle: true,
        title: GameTitleRibbon(title: s.allianceTitle),
      ),
      body: Center(
        child: GamePanel.card(
          margin: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _loadError ?? s.error(null),
                key: const ValueKey('alliance_load_error'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.ivory, fontSize: 14),
              ),
              const SizedBox(height: 12),
              GameButton(
                key: const ValueKey('alliance_retry_btn'),
                label: s.retry,
                icon: Icons.refresh,
                onTap: () => _load(),
              ),
            ],
          ),
        ),
      ),
    );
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
      child: _loading
          ? Scaffold(
              backgroundColor: const Color(0xFF0E1621),
              appBar: AppBar(
                backgroundColor: AppTheme.panel,
                titleSpacing: 0,
                centerTitle: true,
                title: GameTitleRibbon(title: s.allianceTitle),
              ),
              body: const Center(
                child: CircularProgressIndicator(color: AppTheme.gold),
              ),
            )
          : !_known
              ? _buildLoadError(context)
              : _detail == null
                  ? _buildNoAlliance(context)
                  : _buildMemberView(context),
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
          titleSpacing: 0,
          centerTitle: true,
          title: GameTitleRibbon(title: s.allianceTitle),
          bottom: GameTabBar(
            items: [
              (s.allianceBrowse, Icons.search),
              (s.allianceCreate, Icons.flag),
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
                      GameButton(
                        label: s.allianceBrowse,
                        icon: Icons.search,
                        height: 42,
                        onTap: () => _load(query: _searchCtrl.text),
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
                            return GameListCard(
                              margin: const EdgeInsets.only(bottom: 10),
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFF223347),
                                child: Icon(
                                  _emblemIcon(
                                      (a['emblem'] as String?) ?? 'crescent'),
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
                                '${s.power}: ${formatCount((a['power'] as num?)?.toInt() ?? 0)} · ${a['members_count']}/${a['max_members']} · ${open ? s.joinOpen : s.joinApproval}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.sand,
                                ),
                              ),
                              trailing: GameButton(
                                label: requested
                                    ? s.requestSent
                                    : (open ? s.joinNow : s.requestJoin),
                                variant: GameButtonVariant.green,
                                height: 38,
                                onTap: requested
                                    ? null
                                    : () async {
                                        final res = await context
                                            .read<CityCubit>()
                                            .joinAlliance(
                                                (a['id'] as num).toInt());
                                        if (!mounted || res == null) return;
                                        if (res.detail != null) {
                                          setState(() => _detail = res.detail);
                                        } else {
                                          _load(query: _searchCtrl.text);
                                        }
                                      },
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
              child: GamePanel(
                padding: const EdgeInsetsDirectional.all(26),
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
                          GameChip(
                            label: s.emblemName(e),
                            selected: _emblem == e,
                            onTap: () => setState(() => _emblem = e),
                            leading: Icon(_emblemIcon(e),
                                size: 18, color: AppTheme.gold),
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
                        GameChip(
                          label: s.joinOpen,
                          selected: _joinMode == 'open',
                          onTap: () => setState(() => _joinMode = 'open'),
                        ),
                        GameChip(
                          label: s.joinApproval,
                          selected: _joinMode == 'approval',
                          onTap: () => setState(() => _joinMode = 'approval'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    GameButton(
                      label:
                          '${s.allianceCreate} · ${s.exactAmount(costDinar)} ${s.resource('dinar')}',
                      leading: const CurrencyIcon.dinar(),
                      onTap: () async {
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
          toolbarHeight: 66,
          titleSpacing: 0,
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
                    GameTitleRibbon(
                      title: '[${d['tag']}] ${d['name']}',
                      height: 44,
                    ),
                    Text(
                      'R$myRank · ${s.honorPoints}: ${formatCount(myHonor)}',
                      style:
                          const TextStyle(fontSize: 11, color: AppTheme.sand),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              key: const ValueKey('open_alliance_war_btn'),
              tooltip: s.warScreenTitle,
              icon: const Icon(Icons.campaign_outlined, color: AppTheme.gold),
              onPressed: () => showWarScreen(context),
            ),
            IconButton(
              key: const ValueKey('open_alliance_reinforcements_btn'),
              tooltip: s.reinforceTitle,
              icon: const Icon(Icons.shield_outlined, color: AppTheme.gold),
              onPressed: () => showReinforcementScreen(context),
            ),
            IconButton(
              key: const ValueKey('open_alliance_chat_btn'),
              tooltip: s.get('alliance_chat_title'),
              icon: const Icon(Icons.chat_bubble_outline, color: AppTheme.gold),
              onPressed: () async {
                final kicked = await showAllianceChatScreen(
                  context,
                  allianceName: '${d['name'] ?? ''}',
                  allianceTag: '${d['tag'] ?? ''}',
                );
                if (kicked == true && mounted) {
                  _known = false;
                  _load();
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () => _load(),
            ),
            IconButton(
              tooltip: s.leaveAlliance,
              icon: const Icon(Icons.exit_to_app, color: Color(0xFFE06D6D)),
              onPressed: () => _leave(d, myRank, myHonor),
            ),
          ],
          bottom: GameTabBar(
            items: [
              (s.tabMembers, Icons.groups),
              (s.tabHelp, Icons.volunteer_activism),
              (s.tabAllianceTech, Icons.science),
              (s.tabAllianceShop, Icons.storefront),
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

  /// Hours before a city that left, or was removed, can be in an alliance again.
  int _cooldownHours(Map<String, dynamic> d) =>
      (d['rejoin_cooldown_hours'] as num?)?.toInt() ?? 24;

  Future<void> _leave(Map<String, dynamic> d, int myRank, int myHonor) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    // The server removes an alliance when its last member leaves.
    final last = ((d['members'] as List?) ?? const []).length <= 1;
    final text = s.fillAll(last ? 'disband_confirm' : 'leave_confirm', {
      'tag': '${d['tag']}',
      'name': '${d['name']}',
      'honor': myHonor,
      'hours': _cooldownHours(d),
    });
    final sure = await confirmAction(
      context,
      title: last ? s.get('disband_alliance') : s.leaveAlliance,
      message: !last && myRank == 5
          ? '$text\n${s.get('leave_confirm_leader')}'
          : text,
      confirmLabel: last ? s.get('disband_alliance') : s.leaveAlliance,
    );
    if (!sure || !await cubit.leaveAlliance() || !mounted) return;
    _known = false;
    _load();
  }

  Future<void> _openMemberMenu(
      Map<String, dynamic> member, Map<String, dynamic> d, int myRank) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final id = (member['id'] as num).toInt();
    final rank = (member['rank'] as num?)?.toInt() ?? 1;

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => GameDialog(
        title: '${member['city_name']}',
        actions: [
          for (final (key, label, icon, variant) in [
            (
              'reinforce',
              s.reinforceTitle,
              Icons.shield_outlined,
              GameButtonVariant.green,
            ),
            if (myRank == 5 && rank < 4)
              ('r4', s.promoteR4, Icons.arrow_upward, GameButtonVariant.green),
            if (myRank == 5 && rank > 1)
              ('r1', s.demoteR1, Icons.arrow_downward, GameButtonVariant.gold),
            if (myRank == 5)
              (
                'transfer',
                s.transferLeader,
                Icons.workspace_premium,
                GameButtonVariant.gold,
              ),
            if (myRank >= 4 && myRank > rank)
              ('kick', s.kick, Icons.person_remove, GameButtonVariant.red),
            ('block', s.blockPlayer, Icons.block, GameButtonVariant.red),
          ])
            GameButton(
              label: label,
              icon: icon,
              variant: variant,
              onTap: () => Navigator.of(ctx).pop(key),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel, style: const TextStyle(color: AppTheme.sand)),
          ),
        ],
        child: Text(
          'R$rank · ${s.power}: ${formatCount((member['power'] as num?)?.toInt() ?? 0)} · ${s.honorPoints}: ${formatCount((member['honor_points'] as num?)?.toInt() ?? 0)}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.sand, fontSize: 13),
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'reinforce') {
      await showSendReinforcementSheet(
        context,
        targetCityId: (member['city_id'] as num).toInt(),
        targetCityName: '${member['city_name']}',
      );
      return;
    }
    if (action == 'block') {
      await blockPlayerFlow(
        context,
        cityId: (member['city_id'] as num).toInt(),
        cityName: '${member['city_name']}',
      );
      return;
    }
    if (!await _confirmMemberAction(action, member, d)) return;

    final updated = switch (action) {
      'r4' => await cubit.setAllianceMemberRank(id, 4),
      'r1' => await cubit.setAllianceMemberRank(id, 1),
      'transfer' => await cubit.transferAllianceLeadership(id),
      _ => await cubit.kickAllianceMember(id),
    };
    if (mounted && updated != null) setState(() => _detail = updated);
  }

  /// Kicking and handing over leadership can't be undone by the one who does them.
  Future<bool> _confirmMemberAction(
      String action, Map<String, dynamic> member, Map<String, dynamic> d) {
    final s = AppStrings.of(context);
    final kick = action == 'kick';
    if (!kick && action != 'transfer') return Future.value(true);
    final label = kick ? s.kick : s.transferLeader;
    return confirmAction(
      context,
      title: label,
      message: s.fillAll(kick ? 'kick_confirm' : 'transfer_confirm', {
        'name': '${member['city_name']}',
        'hours': _cooldownHours(d),
      }),
      confirmLabel: label,
    );
  }

  Widget _buildMembersTab(
      BuildContext context, Map<String, dynamic> d, int myRank) {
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
          Center(
            child: GameTitleRibbon(title: s.pendingRequests, height: 42),
          ),
          const SizedBox(height: 6),
          for (final r in requests)
            GameListCard(
              leading: IconButton(
                tooltip: s.blockPlayer,
                icon: const Icon(Icons.block, color: Color(0xFFFF9A90)),
                onPressed: () async {
                  final blocked = await blockPlayerFlow(
                    context,
                    cityId: (r['city_id'] as num).toInt(),
                    cityName: '${r['city_name']}',
                  );
                  if (blocked && mounted) _load();
                },
              ),
              title: Text('${r['city_name']}'),
              subtitle: Text('${s.power}: ${formatCount((r['power'] as num?)?.toInt() ?? 0)}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: GameButton(
                      label: s.approve,
                      variant: GameButtonVariant.green,
                      height: 38,
                      onTap: () async {
                        final res = await context
                            .read<CityCubit>()
                            .respondAllianceRequest((r['id'] as num).toInt(),
                                approve: true);
                        if (mounted && res != null) {
                          setState(() => _detail = res);
                        }
                      },
                    ),
                  ),
                  Flexible(
                    child: GameButton(
                      label: s.reject,
                      variant: GameButtonVariant.red,
                      height: 38,
                      onTap: () async {
                        final res = await context
                            .read<CityCubit>()
                            .respondAllianceRequest((r['id'] as num).toInt(),
                                approve: false);
                        if (mounted && res != null) {
                          setState(() => _detail = res);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
        ],
        Center(
          child: GameTitleRibbon(
              title:
                  '${s.tabMembers} (${members.length}/${d['max_members'] ?? 50})',
              height: 42),
        ),
        const SizedBox(height: 6),
        for (final m in members)
          GameListCard(
            onTap: () => showPlayerProfile(
              context,
              cityId: (m['city_id'] as num).toInt(),
              cityName: '${m['city_name']}',
            ),
            margin: const EdgeInsets.only(bottom: 8),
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
              '${s.power}: ${formatCount((m['power'] as num?)?.toInt() ?? 0)} · ${s.honorPoints}: ${formatCount((m['honor_points'] as num?)?.toInt() ?? 0)}',
              style: const TextStyle(fontSize: 12, color: AppTheme.sand),
            ),
            trailing: m['is_me'] == true
                ? null
                : IconButton(
                    tooltip: s.get('member_actions'),
                    icon: const Icon(Icons.more_vert, color: AppTheme.gold),
                    onPressed: () => _openMemberMenu(m, d, myRank),
                  ),
          ),
        const SizedBox(height: 14),
        Center(
          child: GameTitleRibbon(title: s.recentEvents, height: 42),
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

  /// The server sends a plain key: a building, a technology, a troop type or a gear set.
  String _helpLabel(AppStrings s, Map<String, dynamic> help) {
    final key = (help['label_key'] as String?) ?? '';
    return switch (help['type']) {
      'building_upgrade' => s.building(key),
      'research' => s.tech(key),
      'troop_heal' => s.troop(key),
      'forge_craft' => s.setName(key),
      _ => key,
    };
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
            child: GameButton(
              label: s.helpAll,
              icon: Icons.volunteer_activism,
              variant: GameButtonVariant.green,
              onTap: anyHelpable
                  ? () async {
                      final res = await context
                          .read<CityCubit>()
                          .helpAllAllianceActions();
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
                    return GameListCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      title: Text('${h['city_name']} · ${_helpLabel(s, h)}'),
                      subtitle: Text(
                        '${h['helps']} / ${h['max_helps']}',
                        style: const TextStyle(color: AppTheme.sand),
                      ),
                      trailing: GameButton(
                        label: s.helpOne,
                        variant: GameButtonVariant.green,
                        height: 38,
                        onTap: canHelp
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
          GamePanel.card(
            margin: const EdgeInsets.only(bottom: 12),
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
                  GameProgressBar(
                    value: (((t['xp'] as num?)?.toDouble() ?? 0) /
                            ((t['xp_next'] as num?)?.toDouble() ?? 1))
                        .clamp(0.0, 1.0),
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
                        GameButton(
                          label:
                              '${s.donate} ${(entry.value as Map)['amount']} ${s.resource(entry.key)}',
                          height: 38,
                          onTap: used >= cap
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
                        ),
                    ],
                  ),
                ] else
                  Text(s.maxLevel,
                      style: const TextStyle(color: Color(0xFF6BC47D))),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildShopTab(
      BuildContext context, Map<String, dynamic> d, int myHonor) {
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
            '${s.honorPoints}: ${formatCount(myHonor)}',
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

            return GameListCard(
              margin: const EdgeInsets.only(bottom: 8),
              title: Text(
                s.allianceShopName((item['key'] as String?) ?? ''),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                cap != null
                    ? '${s.exactAmount(cost)} ${s.honorPoints} · ($bought/$cap)'
                    : '${s.exactAmount(cost)} ${s.honorPoints}',
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
              trailing: GameButton(
                label: s.buy,
                height: 38,
                onTap: canBuy
                    ? () async {
                        final res = await context
                            .read<CityCubit>()
                            .buyAllianceShopItem(item['key'] as String);
                        if (mounted && res != null) {
                          setState(() => _detail = res);
                        }
                      }
                    : null,
              ),
            );
          }),
        ],
      ],
    );
  }
}
