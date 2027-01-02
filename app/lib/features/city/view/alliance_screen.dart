import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../../rally/view/war_screen.dart';
import '../../reinforcement/view/reinforcement_screen.dart';
import '../../reinforcement/view/send_reinforcement_sheet.dart';
import '../bloc/city_cubit.dart';
import 'alliance_chat_screen.dart';
import 'block_player.dart';
import 'player_profile_dialog.dart';
import 'reconnect_reload.dart';
import 'troop_count_field.dart';

enum AllianceSection { hub, members, tech, help, shop, manage, donations }

/// [replace] takes the place of the screen it is opened from.
Future<void> showAllianceScreen(
  BuildContext context, {
  bool replace = false,
  AllianceSection initialSection = AllianceSection.hub,
}) {
  final cubit = context.read<CityCubit>();
  final route = MaterialPageRoute<void>(
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: AllianceScreen(initialSection: initialSection),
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
  const AllianceScreen({
    super.key,
    this.initialSection = AllianceSection.hub,
  });

  final AllianceSection initialSection;

  @override
  State<AllianceScreen> createState() => _AllianceScreenState();
}

class _AllianceScreenState extends State<AllianceScreen>
    with ReconnectReload {
  @override
  void reloadAfterReconnect() {
    _load(quiet: true);
  }

  Map<String, dynamic>? _detail;
  List<Map<String, dynamic>> _directory = [];
  Map<String, dynamic> _rules = const {};
  bool _loading = true;

  /// Whether the server ever told us which alliance (or none) the player is in.
  bool _known = false;
  String? _loadError;
  String? _actionError;

  late AllianceSection _section = widget.initialSection;
  bool _donationsWeekTab = true;
  int _noAllianceTab = 0;
  int _membersSort = 0; // 0 = by rank, 1 = by power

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

  /// [quiet] keeps the page and its message on screen while it is read again.
  Future<void> _load({String? query, bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _actionError = null;
      });
    }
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
        if (_known) {
          _actionError = text;
        } else {
          _loadError = text;
        }
      });
    }
  }

  Widget _pinnedErrorBar() {
    final msg = _actionError;
    if (msg == null || msg.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Container(
        key: const ValueKey('alliance_error_banner'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xE63D1214),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE06D6D)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline,
                color: Color(0xFFFF9A90), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                msg,
                style: const TextStyle(
                  color: Color(0xFFFFD0CC),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            GestureDetector(
              onTap: () => setState(() => _actionError = null),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close, color: Color(0xFFFF9A90), size: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadError(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Screen(
      title: s.allianceTitle,
      body: Kit2LoadError(
        key: const ValueKey('alliance_load_error'),
        message: _loadError ?? s.error(null),
        retryKey: const ValueKey('alliance_retry_btn'),
        onRetry: _load,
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
          setState(() {
            _actionError = s.error(err.code, network: err.isNetwork);
          });
          context.read<CityCubit>().clearActionError();
        }
      },
      child: _loading
          ? Kit2Screen(
              title: s.allianceTitle,
              body: const Center(
                child: CircularProgressIndicator(color: Kit2Colors.title),
              ),
            )
          : !_known
              ? _buildLoadError(context)
              : _detail == null
                  ? _buildNoAlliance(context)
                  : _buildMemberShell(context),
    );
  }

  // ---------------------------------------------------------------- No Alliance (13b)

  Widget _buildNoAlliance(BuildContext context) {
    final s = AppStrings.of(context);
    final emblems = ((_rules['emblems'] as List?) ??
            const ['crescent', 'falcon', 'castle', 'sword', 'palm', 'star'])
        .map((e) => e.toString())
        .toList();
    final costDinar = (_rules['create_cost_dinar'] as num?)?.toInt() ?? 500;

    return Kit2Screen(
      title: s.allianceTitle,
      tabs: Kit2Tabs<int>(
        current: _noAllianceTab,
        items: [
          (value: 0, label: s.allianceBrowse, count: 0),
          (value: 1, label: s.allianceCreate, count: 0),
        ],
        onChanged: (v) => setState(() {
          _noAllianceTab = v;
          _actionError = null;
        }),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          GameAssetImage(
            assetPath: GameArt.uiBg('alliance'),
            fit: BoxFit.cover,
            decodeWidth: MediaQuery.sizeOf(context).width,
            fallback: const SizedBox.shrink(),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xA60B1526), Color(0xF20A1220)],
              ),
            ),
          ),
          Column(
            children: [
              _pinnedErrorBar(),
              Expanded(
                child: _noAllianceTab == 0
                    ? _buildBrowseTab(context, s)
                    : _buildCreateTab(context, s, emblems),
              ),
            ],
          ),
        ],
      ),
      bottom: _noAllianceTab == 1
          ? _FixedBottomButton(
              child: GameButton(
                key: const ValueKey('alliance_create_submit_btn'),
                label:
                    '${s.allianceCreate} · ${s.exactAmount(costDinar)} ${s.resource('dinar')}',
                leading: const CurrencyIcon.dinar(size: 18),
                variant: GameButtonVariant.green,
                height: 46,
                onTap: () async {
                  setState(() => _actionError = null);
                  final detail = await context.read<CityCubit>().createAlliance(
                        name: _nameCtrl.text,
                        tag: _tagCtrl.text,
                        emblem: _emblem,
                        joinMode: _joinMode,
                      );
                  if (!mounted || detail == null) return;
                  setState(() {
                    _detail = detail;
                    _section = AllianceSection.hub;
                  });
                },
              ),
            )
          : null,
    );
  }

  Widget _buildBrowseTab(BuildContext context, AppStrings s) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Kit2Card(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    style: const TextStyle(color: AppTheme.ivory, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: s.allianceSearchHint,
                      hintStyle: const TextStyle(color: AppTheme.sand),
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xCC0A1220),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide:
                            const BorderSide(color: Color(0x66D9A441)),
                      ),
                    ),
                    onSubmitted: (q) => _load(query: q),
                  ),
                ),
                const SizedBox(width: 8),
                GameButton(
                  key: const ValueKey('alliance_search_btn'),
                  label: s.searchBtn,
                  icon: Icons.search,
                  height: 40,
                  onTap: () => _load(query: _searchCtrl.text),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _directory.isEmpty
              ? Kit2Empty(s.noAlliancesFound)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
                  itemCount: _directory.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final a = _directory[i];
                    final open = a['join_mode'] == 'open';
                    final requested = a['requested'] == true;
                    final emblem = (a['emblem'] as String?) ?? 'crescent';
                    final power = (a['power'] as num?)?.toInt() ?? 0;
                    final count = (a['members_count'] as num?)?.toInt() ?? 0;
                    final max = (a['max_members'] as num?)?.toInt() ?? 50;
                    final lacks = (a['lacks'] as Map?) ?? const {};
                    final lacksParts = <String>[
                      if ((lacks['palace_level'] as num?) != null)
                        s.allianceLacksPalace(
                            (lacks['palace_level'] as num).toInt()),
                      if ((lacks['power'] as num?) != null)
                        s.allianceLacksPower(
                            formatCount((lacks['power'] as num).toInt())),
                    ];

                    return Kit2Card(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          _EmblemFrame(emblem: emblem, size: 48),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '[${a['tag']}] ${a['name']}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: Kit2Colors.title,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${s.power}: ${formatCount(power)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.ivory,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      AppStrings.ltr('$count/$max'),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.sand,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Kit2Chip(
                                      open ? s.joinOpen : s.joinApproval,
                                      good: open ? true : null,
                                    ),
                                    if ((a['min_palace_level'] as num?) != null)
                                      Kit2Chip(
                                        s.allianceNeedsPalace(
                                            (a['min_palace_level'] as num)
                                                .toInt()),
                                        good: !lacks.containsKey('palace_level')
                                            ? true
                                            : null,
                                      ),
                                    if ((a['min_power'] as num?) != null)
                                      Kit2Chip(
                                        s.allianceNeedsPower(formatCount(
                                            (a['min_power'] as num).toInt())),
                                        good: !lacks.containsKey('power')
                                            ? true
                                            : null,
                                      ),
                                  ],
                                ),
                                if (lacksParts.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    s.allianceLacks(lacksParts.join(' · ')),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFFE05246),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          GameButton(
                            label: requested
                                ? s.requestSent
                                : (open ? s.joinNow : s.requestJoin),
                            variant: GameButtonVariant.green,
                            height: 40,
                            onTap: requested
                                ? null
                                : () async {
                                    setState(() => _actionError = null);
                                    final res = await context
                                        .read<CityCubit>()
                                        .joinAlliance(
                                            (a['id'] as num).toInt());
                                    if (!mounted || res == null) return;
                                    if (res.detail != null) {
                                      setState(() {
                                        _detail = res.detail;
                                        _section = AllianceSection.hub;
                                      });
                                    } else {
                                      _load(query: _searchCtrl.text);
                                    }
                                  },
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

  Widget _buildCreateTab(
      BuildContext context, AppStrings s, List<String> emblems) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      child: Kit2Card(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameCtrl,
              maxLength: 40,
              style: const TextStyle(color: AppTheme.ivory),
              decoration: InputDecoration(
                labelText: s.allianceName,
                filled: true,
                fillColor: const Color(0xCC0A1220),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _tagCtrl,
              maxLength: 3,
              style: const TextStyle(color: AppTheme.ivory),
              decoration: InputDecoration(
                labelText: s.allianceTag,
                filled: true,
                fillColor: const Color(0xCC0A1220),
                border: const OutlineInputBorder(),
              ),
            ),
            Kit2Section(s.allianceEmblem),
            TileGrid(
              columns: 3,
              gap: 8,
              children: [
                for (final e in emblems)
                  Semantics(
                    button: true,
                    selected: _emblem == e,
                    label: s.emblemName(e),
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _emblem = e),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ItemTile(
                            picture: GameArt.emblem(e),
                            name: s.emblemName(e),
                            rarity: _emblem == e
                                ? GameRarity.legendary
                                : GameRarity.rare,
                            selected: _emblem == e,
                            fallbackIcon: _emblemIcon(e),
                          ),
                          const SizedBox(height: 3),
                          TwoLineName(
                            s.emblemName(e),
                            fontSize: 12,
                            color: _emblem == e
                                ? Kit2Colors.title
                                : AppTheme.ivory,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            Kit2Section(s.allianceJoinMode),
            Row(
              children: [
                Expanded(
                  child: _SelectablePill(
                    label: s.joinOpen,
                    selected: _joinMode == 'open',
                    onTap: () => setState(() => _joinMode = 'open'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SelectablePill(
                    label: s.joinApproval,
                    selected: _joinMode == 'approval',
                    onTap: () => setState(() => _joinMode = 'approval'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- Member Shell

  Widget _buildMemberShell(BuildContext context) {
    final d = _detail!;
    final myRank = (d['my_rank'] as num?)?.toInt() ?? 1;
    final myHonor = (d['my_honor'] as num?)?.toInt() ?? 0;

    final canPopDirect = _section == AllianceSection.hub ||
        widget.initialSection != AllianceSection.hub;

    final screen = switch (_section) {
      AllianceSection.hub => _buildHubScreen(context, d, myHonor),
      AllianceSection.members => _buildMembersScreen(context, d, myRank),
      AllianceSection.tech => _buildTechScreen(context, d),
      AllianceSection.help => _buildHelpScreen(context, d),
      AllianceSection.shop => _buildShopScreen(context, d, myHonor),
      AllianceSection.manage => _buildManageScreen(context, d, myRank, myHonor),
      AllianceSection.donations => _buildDonationsScreen(context, d),
    };

    return PopScope(
      canPop: canPopDirect,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _section != AllianceSection.hub) {
          setState(() {
            _section = AllianceSection.hub;
            _actionError = null;
          });
        }
      },
      child: screen,
    );
  }

  // ---------------------------------------------------------------- Screen 13: Alliance Hub

  Widget _buildHubScreen(
      BuildContext context, Map<String, dynamic> d, int myHonor) {
    final s = AppStrings.of(context);
    final members = ((d['members'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final helps = ((d['helps'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final events = ((d['events'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final emblem = (d['emblem'] as String?) ?? 'crescent';
    final maxMembers = (d['max_members'] as num?)?.toInt() ?? 50;
    final power = (d['power'] as num?)?.toInt() ??
        members.fold<int>(
            0, (sum, m) => sum + ((m['power'] as num?)?.toInt() ?? 0));
    final leader = members.cast<Map<String, dynamic>?>().firstWhere(
          (m) => (m?['rank'] as num?)?.toInt() == 5,
          orElse: () => members.isNotEmpty ? members.first : null,
        );
    final leaderName = (leader?['city_name'] as String?) ?? '';

    final used = (d['donations_today'] as num?)?.toInt() ?? 0;
    final cap = (d['daily_donations_cap'] as num?)?.toInt() ?? 10;
    final donationsRemaining = (cap - used).clamp(0, cap);
    final helpableCount = helps.where((h) => h['can_help'] == true).length;
    final cityBadges = context.select((CityCubit c) => c.state.city?.badges);
    final warIncomingCount = (d['incoming_attacks_count'] as num?)?.toInt() ??
        (cityBadges?['alliance_incoming_attacks'] ?? 0);

    final latestEvent = events.isNotEmpty ? events.first : null;

    return Kit2Screen(
      title: s.allianceTitle,
      trailing: Kit2RoundButton(
        label: s.retry,
        size: 38,
        onTap: () => _load(),
        child: const Icon(Icons.refresh, size: 18, color: Kit2Colors.title),
      ),
      body: Column(
        children: [
          _pinnedErrorBar(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                // Top alliance banner on ui/bg/alliance (no alliance level — server doesn't have it)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 102),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: GameAssetImage(
                          assetPath: GameArt.uiBg('alliance'),
                          fit: BoxFit.cover,
                          decodeWidth: MediaQuery.sizeOf(context).width,
                          fallback: const ColoredBox(color: Color(0xFF1B2A42)),
                        ),
                      ),
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x550B1526), Color(0xE60B1526)],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        child: Row(
                          children: [
                            _EmblemFrame(emblem: emblem, size: 68),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '[${d['tag']}] ${d['name']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Kit2Colors.title,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      shadows: [
                                        Shadow(
                                            color: Colors.black, blurRadius: 4),
                                      ],
                                    ),
                                  ),
                                  if (leaderName.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      '${s.get('alliance_leader_label')}: $leaderName',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppTheme.ivory,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 2),
                                  Text(
                                    s.allianceMembersRatio(
                                        members.length, maxMembers),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppTheme.ivory,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${s.power}: ${formatCount(power)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Kit2Colors.title,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (latestEvent != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                    child: _LatestEventStrip(
                      text: _formatEventLine(context, s, latestEvent),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Column(
                    children: [
                      _HubPictureTile(
                        key: const ValueKey('open_alliance_war_btn'),
                        picture: GameArt.reportBanner('rally'),
                        title: s.warScreenTitle,
                        subtitle: s.allianceWarCardSub,
                        count: warIncomingCount,
                        onTap: () => showWarScreen(context),
                      ),
                      const SizedBox(height: 8),
                      _HubPictureTile(
                        key: const ValueKey('open_alliance_reinforcements_btn'),
                        picture: GameArt.reportBanner('defense'),
                        title: s.reinforceTitle,
                        subtitle: s.allianceReinfCardSub,
                        onTap: () => showReinforcementScreen(context),
                      ),
                      const SizedBox(height: 8),
                      _HubPictureTile(
                        key: const ValueKey('open_alliance_tech_btn'),
                        picture: GameArt.buildingInterior('house_of_wisdom')!,
                        title: s.allianceTechCard,
                        subtitle: donationsRemaining > 0
                            ? s.allianceDonationsLeft(donationsRemaining)
                            : s.allianceDonatedToday(used, cap),
                        count: donationsRemaining,
                        onTap: () => setState(() {
                          _section = AllianceSection.tech;
                          _actionError = null;
                        }),
                      ),
                      const SizedBox(height: 8),
                      _HubPictureTile(
                        key: const ValueKey('open_alliance_donations_btn'),
                        picture: GameArt.buildingInterior('embassy')!,
                        title: s.allianceDonationsCard,
                        subtitle: s.allianceDonationsSub,
                        onTap: () => setState(() {
                          _section = AllianceSection.donations;
                          _actionError = null;
                        }),
                      ),
                      const SizedBox(height: 8),
                      _HubPictureTile(
                        key: const ValueKey('open_alliance_help_btn'),
                        picture: GameArt.buildingInterior('embassy')!,
                        title: s.allianceHelpCard,
                        subtitle: helpableCount > 0
                            ? s.allianceHelpsWaiting(helpableCount)
                            : s.noHelpsNow,
                        count: helpableCount,
                        onTap: () => setState(() {
                          _section = AllianceSection.help;
                          _actionError = null;
                        }),
                      ),
                      const SizedBox(height: 8),
                      _HubPictureTile(
                        key: const ValueKey('open_alliance_shop_btn'),
                        picture: GameArt.buildingInterior('market')!,
                        title: s.allianceShopCard,
                        subtitle: '${s.honorPoints}: ${formatCount(myHonor)}',
                        onTap: () => setState(() {
                          _section = AllianceSection.shop;
                          _actionError = null;
                        }),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottom: Kit2ActionBar(
        actions: [
          (
            icon: Icons.groups,
            label: s.tabMembers,
            onTap: () => setState(() {
              _section = AllianceSection.members;
              _actionError = null;
            }),
          ),
          (
            icon: Icons.chat_bubble_outline,
            label: s.allianceChatShort,
            onTap: () async {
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
          (
            icon: Icons.settings_outlined,
            label: s.allianceManage,
            onTap: () => setState(() {
              _section = AllianceSection.manage;
              _actionError = null;
            }),
          ),
        ],
      ),
    );
  }

  String _formatEventLine(
      BuildContext context, AppStrings s, Map<String, dynamic> ev) {
    final actor = (ev['actor_name'] as String?) ?? '';
    final label = s.allianceEventLabel((ev['type'] as String?) ?? 'joined');
    final rawTime = ev['created_at'] as String?;
    final parsed = rawTime != null ? DateTime.tryParse(rawTime) : null;
    if (parsed != null) {
      final now = context.read<CityCubit>().state.now ?? DateTime.now().toUtc();
      final diff = now.difference(parsed.toUtc());
      final ago = s.ago(diff.isNegative ? Duration.zero : diff);
      return '$actor — $label · $ago';
    }
    return '$actor — $label';
  }

  // ---------------------------------------------------------------- Manage (Requests, Events, Leave)

  /// Night 3 / stage 7: R4/R5 set the description, the join mode and the floor.
  Future<void> _openAllianceSettings(
      BuildContext context, Map<String, dynamic> d) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final id = (d['id'] as num?)?.toInt() ?? 0;
    final descCtrl = TextEditingController(
      text: (d['description'] as String?) ?? '',
    );
    final palaceCtrl = TextEditingController(
      text: (d['min_palace_level'] as num?)?.toInt().toString() ?? '',
    );
    final powerCtrl = TextEditingController(
      text: (d['min_power'] as num?)?.toInt().toString() ?? '',
    );
    var mode = (d['join_mode'] as String?) ?? 'open';
    var saving = false;
    ApiException? error;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (innerCtx, setSheet) => Kit2Sheet(
          title: s.allianceSettings,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.allianceSettingsDesc,
                  style: const TextStyle(color: AppTheme.sand, fontSize: 12)),
              TextField(
                key: const ValueKey('alliance_settings_desc'),
                controller: descCtrl,
                maxLength: 200,
                decoration: const InputDecoration(counterText: ''),
              ),
              const SizedBox(height: 8),
              Text(s.allianceSettingsMode,
                  style: const TextStyle(color: AppTheme.sand, fontSize: 12)),
              Row(
                children: [
                  Expanded(
                    child: GameButton(
                      label: s.joinOpen,
                      variant: mode == 'open'
                          ? GameButtonVariant.green
                          : GameButtonVariant.gold,
                      height: 36,
                      onTap: () => setSheet(() => mode = 'open'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GameButton(
                      label: s.joinApproval,
                      variant: mode == 'approval'
                          ? GameButtonVariant.green
                          : GameButtonVariant.gold,
                      height: 36,
                      onTap: () => setSheet(() => mode = 'approval'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('alliance_settings_palace'),
                      controller: palaceCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: s.allianceSettingsPalace,
                        hintText: s.allianceSettingsNone,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('alliance_settings_power'),
                      controller: powerCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: s.allianceSettingsPower,
                        hintText: s.allianceSettingsNone,
                      ),
                    ),
                  ),
                ],
              ),
              // Said here: a snack bar would open behind this sheet.
              if (error case final e?)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    s.error(e.code, network: e.isNetwork),
                    key: const ValueKey('alliance_settings_error'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Color(0xFFE05246), fontSize: 12),
                  ),
                ),
              const SizedBox(height: 12),
              GameButton(
                key: const ValueKey('alliance_settings_save'),
                label: s.allianceSettingsSave,
                variant: GameButtonVariant.green,
                height: 42,
                onTap: saving
                    ? null
                    : () async {
                        setSheet(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await cubit.updateAllianceSettings(
                            id,
                            description: descCtrl.text.trim(),
                            joinMode: mode,
                            minPalaceLevel:
                                int.tryParse(palaceCtrl.text.trim()) ?? 0,
                            minPower: int.tryParse(powerCtrl.text.trim()) ?? 0,
                          );
                          if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(s.allianceSettingsSaved)),
                            );
                            setState(() {});
                          }
                        } catch (e) {
                          if (sheetCtx.mounted) {
                            setSheet(() {
                              saving = false;
                              error = ApiException.of(e);
                            });
                          }
                        }
                      },
              ),
            ],
          ),
        ),
      ),
    );

    // The sheet's exit animation still holds these fields; let it finish first.
    Future<void>.delayed(const Duration(seconds: 1), () {
      descCtrl.dispose();
      palaceCtrl.dispose();
      powerCtrl.dispose();
    });
  }

  /// Night 3 / stage 7: donations this week and all time, with my row and the total pinned below.
  Widget _buildDonationsScreen(BuildContext context, Map<String, dynamic> d) {
    final week = _donationsWeekTab;

    return DonationsPanel(
      key: ValueKey('alliance_donations_$week'),
      weekTab: week,
      onTab: (value) => setState(() => _donationsWeekTab = value),
    );
  }

  Widget _buildManageScreen(BuildContext context, Map<String, dynamic> d,
      int myRank, int myHonor) {
    final s = AppStrings.of(context);
    final requests = ((d['requests'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final events = ((d['events'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final last = ((d['members'] as List?) ?? const []).length <= 1;

    return Kit2Screen(
      title: s.allianceManage,
      body: Column(
        children: [
          _pinnedErrorBar(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
              children: [
                if (myRank >= 4) ...[
                  Kit2Section(s.allianceSettings),
                  Kit2Card(
                    child: GameButton(
                      key: const ValueKey('alliance_settings_btn'),
                      label: s.allianceSettings,
                      height: 40,
                      onTap: () => _openAllianceSettings(context, d),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Kit2Section(s.pendingRequests),
                  if (requests.isEmpty)
                    Kit2Card(
                      child: Center(
                        child: Text(
                          s.allianceNoRequests,
                          style: const TextStyle(color: AppTheme.sand),
                        ),
                      ),
                    )
                  else
                    for (final r in requests)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Kit2Card(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: s.blockPlayer,
                                icon: const Icon(Icons.block,
                                    color: Kit2Colors.theirs),
                                onPressed: () async {
                                  final blocked = await blockPlayerFlow(
                                    context,
                                    cityId: (r['city_id'] as num).toInt(),
                                    cityName: '${r['city_name']}',
                                  );
                                  if (blocked && mounted) _load();
                                },
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${r['city_name']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppTheme.ivory,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      '${s.power}: ${formatCount((r['power'] as num?)?.toInt() ?? 0)}',
                                      style: const TextStyle(
                                        color: AppTheme.sand,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              GameButton(
                                label: s.approve,
                                variant: GameButtonVariant.green,
                                height: 36,
                                onTap: () async {
                                  final res = await context
                                      .read<CityCubit>()
                                      .respondAllianceRequest(
                                          (r['id'] as num).toInt(),
                                          approve: true);
                                  if (mounted && res != null) {
                                    setState(() => _detail = res);
                                  }
                                },
                              ),
                              const SizedBox(width: 6),
                              GameButton(
                                label: s.reject,
                                variant: GameButtonVariant.red,
                                height: 36,
                                onTap: () async {
                                  final res = await context
                                      .read<CityCubit>()
                                      .respondAllianceRequest(
                                          (r['id'] as num).toInt(),
                                          approve: false);
                                  if (mounted && res != null) {
                                    setState(() => _detail = res);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
                Kit2Section(s.recentEvents),
                if (events.isEmpty)
                  Kit2Card(
                    child: Center(
                      child: Text(
                        s.allianceNoEvents,
                        style: const TextStyle(color: AppTheme.sand),
                      ),
                    ),
                  )
                else
                  Kit2Card(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (i, ev) in events.indexed) ...[
                          if (i > 0)
                            const Divider(
                                color: Color(0x33D9A441), height: 14),
                          Text(
                            _formatEventLine(context, s, ev),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.ivory,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottom: _FixedBottomButton(
        child: GameButton(
          key: const ValueKey('alliance_leave_btn'),
          label: last ? s.get('disband_alliance') : s.leaveAlliance,
          icon: Icons.exit_to_app,
          variant: GameButtonVariant.red,
          height: 46,
          onTap: () => _leave(d, myRank, myHonor),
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
      'honor': s.exactAmount(myHonor),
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
    _section = AllianceSection.hub;
    _load();
  }

  Future<void> _openMemberMenu(
      Map<String, dynamic> member, Map<String, dynamic> d, int myRank) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final id = (member['id'] as num).toInt();
    final rank = (member['rank'] as num?)?.toInt() ?? 1;
    final cityId = (member['city_id'] as num?)?.toInt() ?? 0;

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => GameDialog(
        title: '${member['city_name']}',
        actions: [
          for (final (key, label, icon, variant) in [
            if (cityId > 0)
              (
                'profile',
                s.allianceOpenProfile,
                Icons.person_outline,
                GameButtonVariant.gold,
              ),
            (
              'reinforce',
              s.reinforceTitle,
              Icons.shield_outlined,
              GameButtonVariant.green,
            ),
            if (myRank == 5 && rank < 5)
              (
                'rank',
                s.changeRank,
                Icons.military_tech,
                GameButtonVariant.green,
              ),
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
    if (action == 'profile') {
      await showPlayerProfile(
        context,
        cityId: cityId,
        cityName: '${member['city_name']}',
      );
      return;
    }
    if (action == 'reinforce') {
      await showSendReinforcementSheet(
        context,
        targetCityId: cityId,
        targetCityName: '${member['city_name']}',
      );
      return;
    }
    if (action == 'block') {
      await blockPlayerFlow(
        context,
        cityId: cityId,
        cityName: '${member['city_name']}',
      );
      return;
    }
    if (action == 'rank') {
      final picked = await _pickRank(member, rank);
      if (picked == null || !mounted) return;
      final updated = await cubit.setAllianceMemberRank(id, picked);
      if (mounted && updated != null) setState(() => _detail = updated);
      return;
    }
    if (!await _confirmMemberAction(action, member, d)) return;

    final updated = switch (action) {
      'transfer' => await cubit.transferAllianceLeadership(id),
      _ => await cubit.kickAllianceMember(id),
    };
    if (mounted && updated != null) setState(() => _detail = updated);
  }

  /// The ranks a leader may give, R4 down to R1. The member's own rank is switched off;
  /// R5 moves only by handing over leadership.
  Future<int?> _pickRank(Map<String, dynamic> member, int current) {
    final s = AppStrings.of(context);
    return showDialog<int>(
      context: context,
      builder: (ctx) => GameDialog(
        title: s.changeRank,
        actions: [
          for (var r = 4; r >= 1; r--)
            GameButton(
              key: ValueKey('alliance_rank_pick_$r'),
              label: 'R$r ${s.allianceRankTitle(r)}',
              variant:
                  r > current ? GameButtonVariant.green : GameButtonVariant.gold,
              onTap: r == current ? null : () => Navigator.of(ctx).pop(r),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel, style: const TextStyle(color: AppTheme.sand)),
          ),
        ],
        child: Text(
          '${member['city_name']} · R$current',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.sand, fontSize: 13),
        ),
      ),
    );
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

  // ---------------------------------------------------------------- Screen 14: Members

  String? _lastSeenText(BuildContext context, AppStrings s, dynamic raw) {
    if (raw is! String || raw.isEmpty) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    final now = context.read<CityCubit>().state.now ?? DateTime.now().toUtc();
    var diff = now.difference(parsed.toUtc());
    if (diff < const Duration(minutes: 1)) {
      diff = const Duration(minutes: 1);
    }
    return s.ago(diff);
  }

  Widget _buildMembersScreen(
      BuildContext context, Map<String, dynamic> d, int myRank) {
    final s = AppStrings.of(context);
    final myHonor = (d['my_honor'] as num?)?.toInt() ?? 0;
    final members = ((d['members'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();

    final byPower = [...members]..sort((a, b) =>
        ((b['power'] as num?)?.toInt() ?? 0)
            .compareTo((a['power'] as num?)?.toInt() ?? 0));

    return Kit2Screen(
      title: s.tabMembers,
      trailing: Container(
        height: 28,
        constraints: const BoxConstraints(maxWidth: 94),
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
              const Icon(Icons.stars, size: 14, color: Kit2Colors.title),
              const SizedBox(width: 4),
              Text(
                formatCount(myHonor),
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
      tabs: Kit2Tabs<int>(
        current: _membersSort,
        items: [
          (value: 0, label: s.allianceByRank, count: 0),
          (value: 1, label: s.allianceByPower, count: 0),
        ],
        onChanged: (v) => setState(() => _membersSort = v),
      ),
      body: Column(
        children: [
          _pinnedErrorBar(),
          Expanded(
            child: _membersSort == 0
                ? _buildMembersByRank(context, s, d, members, myRank)
                : _buildMembersByPower(context, s, d, byPower, myRank),
          ),
        ],
      ),
    );
  }

  Widget _buildMembersByRank(
    BuildContext context,
    AppStrings s,
    Map<String, dynamic> d,
    List<Map<String, dynamic>> members,
    int myRank,
  ) {
    final groups = <int, List<Map<String, dynamic>>>{};
    for (final m in members) {
      final r = ((m['rank'] as num?)?.toInt() ?? 1).clamp(1, 5);
      groups.putIfAbsent(r, () => []).add(m);
    }
    for (final list in groups.values) {
      list.sort((a, b) => ((b['power'] as num?)?.toInt() ?? 0)
          .compareTo((a['power'] as num?)?.toInt() ?? 0));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      children: [
        for (var rank = 5; rank >= 1; rank--)
          if ((groups[rank] ?? const []).isNotEmpty) ...[
            _RankGroupHeader(
              rank: rank,
              title: 'R$rank ${s.allianceRankTitle(rank)}',
              count: groups[rank]!.length,
            ),
            const SizedBox(height: 6),
            if (rank == 5 && groups[rank]!.length == 1)
              _buildMemberCard(context, s, d, groups[rank]!.first, myRank,
                  wide: true)
            else
              LayoutBuilder(
                builder: (context, box) {
                  const gap = 8.0;
                  final cardW = ((box.maxWidth - gap) / 2).floorToDouble();
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final m in groups[rank]!)
                        SizedBox(
                          width: cardW,
                          child: _buildMemberCard(context, s, d, m, myRank),
                        ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _buildMembersByPower(
    BuildContext context,
    AppStrings s,
    Map<String, dynamic> d,
    List<Map<String, dynamic>> members,
    int myRank,
  ) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      itemCount: members.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) => _buildMemberCard(
        context,
        s,
        d,
        members[i],
        myRank,
        wide: true,
        showRankBadge: true,
      ),
    );
  }

  Widget _buildMemberCard(
    BuildContext context,
    AppStrings s,
    Map<String, dynamic> d,
    Map<String, dynamic> m,
    int myRank, {
    bool wide = false,
    bool showRankBadge = false,
  }) {
    final rank = ((m['rank'] as num?)?.toInt() ?? 1).clamp(1, 5);
    final isMe = m['is_me'] == true;
    final cityId = (m['city_id'] as num?)?.toInt();
    final name = (m['city_name'] as String?) ?? '';
    final power = (m['power'] as num?)?.toInt() ?? 0;
    final palaceLevel = (m['palace_level'] as num?)?.toInt() ?? 1;
    final lastSeen = _lastSeenText(context, s, m['last_active_at']);

    final (topColor, botColor, borderColor) = switch (rank) {
      5 => (
          const Color(0xFF56401A),
          const Color(0xFF281D0C),
          const Color(0xFFE5B84B),
        ),
      4 => (
          const Color(0xFF3E2252),
          const Color(0xFF1E122B),
          const Color(0xFFA774D6),
        ),
      _ => (
          const Color(0xFF1C3554),
          const Color(0xFF0E1B2E),
          const Color(0x995B8BC4),
        ),
    };

    void onTapCard() {
      if (isMe) {
        if (cityId != null && cityId > 0) {
          showPlayerProfile(context, cityId: cityId, cityName: name);
        }
      } else {
        _openMemberMenu(m, d, myRank);
      }
    }

    return Semantics(
      button: true,
      label: name,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTapCard,
        child: Container(
          padding: EdgeInsets.all(wide ? 10 : 7),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [topColor, botColor],
            ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isMe ? Kit2Colors.title : borderColor,
              width: isMe ? 1.8 : 1.2,
            ),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: wide ? 54 : 44,
                  height: wide ? 60 : 52,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      GameAssetImage(
                        assetPath: GameArt.playerAvatar(cityId, isMe: isMe),
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        decodeWidth: 112,
                        fallback: const ColoredBox(
                          color: Color(0xFF1B2A42),
                          child: Icon(Icons.person, color: Kit2Colors.title),
                        ),
                      ),
                      if (showRankBadge)
                        PositionedDirectional(
                          bottom: 2,
                          start: 2,
                          child: GameAssetImage(
                            assetPath: GameArt.rank('r$rank'),
                            width: 18,
                            height: 18,
                            decodeWidth: 36,
                            fallback: const SizedBox.shrink(),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: wide ? 10 : 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              name,
                              maxLines: 1,
                              style: const TextStyle(
                                color: Kit2Colors.title,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                        if (!isMe)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _openMemberMenu(m, d, myRank),
                            child: const Padding(
                              padding: EdgeInsets.all(2),
                              child: Icon(
                                Icons.more_vert,
                                size: 16,
                                color: Kit2Colors.title,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        '${s.power}: ${formatCount(power)}',
                        maxLines: 1,
                        style: const TextStyle(
                          color: AppTheme.ivory,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        '${s.building('palace')} $palaceLevel',
                        maxLines: 1,
                        style: const TextStyle(
                          color: AppTheme.sand,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    if (lastSeen != null)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          lastSeen,
                          maxLines: 1,
                          style: const TextStyle(
                            color: Color(0xFFB7C7DC),
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- Screen 18b: Help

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

  String _helpPicture(Map<String, dynamic> help) {
    final key = (help['label_key'] as String?) ?? '';
    return switch (help['type']) {
      'building_upgrade' => GameArt.itemPicture('speedup_building'),
      'research' => key.isNotEmpty
          ? GameArt.researchTech(key)
          : GameArt.itemPicture('speedup_research'),
      'troop_heal' => GameArt.itemPicture('speedup_healing'),
      'forge_craft' => key.isNotEmpty
          ? GameArt.setBadge(key)
          : GameArt.itemPicture('speedup_bronze'),
      _ => GameArt.itemPicture('speedup_bronze'),
    };
  }

  Widget _buildHelpScreen(BuildContext context, Map<String, dynamic> d) {
    final s = AppStrings.of(context);
    final helps = ((d['helps'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final helpableCount = helps.where((h) => h['can_help'] == true).length;

    return Kit2Screen(
      title: s.allianceHelpCard,
      body: Column(
        children: [
          Kit2Banner(
            picture: GameArt.buildingInterior('embassy')!,
            height: 86,
            children: [
              PositionedDirectional(
                bottom: 10,
                start: 14,
                end: 14,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        helpableCount > 0
                            ? s.allianceHelpsWaiting(helpableCount)
                            : s.noHelpsNow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Kit2Colors.title,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          _pinnedErrorBar(),
          Expanded(
            child: helps.isEmpty
                ? Kit2Empty(s.noHelpsNow)
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                    itemCount: helps.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final h = helps[i];
                      final canHelp = h['can_help'] == true;
                      final count = (h['helps'] as num?)?.toInt() ?? 0;
                      final max = (h['max_helps'] as num?)?.toInt() ?? 10;
                      final label = _helpLabel(s, h);

                      return Kit2Card(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 50,
                              height: 50,
                              child: ItemTile(
                                picture: _helpPicture(h),
                                name: label,
                                rarity: GameRarity.rare,
                                fallbackIcon: Icons.volunteer_activism,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${h['city_name']} · $label',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppTheme.ivory,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Kit2Bar(
                                          height: 8,
                                          parts: [
                                            (
                                              max > 0 ? count / max : 0.0,
                                              Kit2Colors.mine,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        AppStrings.ltr('$count/$max'),
                                        style: const TextStyle(
                                          color: Kit2Colors.title,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            GameButton(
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
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottom: _FixedBottomButton(
        child: GameButton(
          key: const ValueKey('alliance_help_all_btn'),
          label: s.helpAll,
          icon: Icons.volunteer_activism,
          variant: GameButtonVariant.green,
          height: 46,
          onTap: helpableCount > 0
              ? () async {
                  final res = await context
                      .read<CityCubit>()
                      .helpAllAllianceActions();
                  if (mounted && res != null) setState(() => _detail = res);
                }
              : null,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- Screen 16: Tech & Donations

  String _techPicture(String techKey) => switch (techKey) {
        'collective_builders' => GameArt.researchTech('architecture'),
        'scholars_guild' => GameArt.researchTech('scholarship'),
        'brotherhood_steel' => GameArt.researchTech('war_command'),
        'united_granaries' => GameArt.researchTech('storage'),
        _ => GameArt.researchTech('scholarship'),
      };

  String _techEffectSummary(AppStrings s, Map<String, dynamic> tech) {
    final effects = tech['effects'];
    if (effects is! Map || effects.isEmpty) return '';
    final level = (tech['level'] as num?)?.toInt() ?? 0;
    final multiplier = level > 0 ? level : 1;
    final entries = effects.entries.toList();
    String pct(num perLvl) {
      final total = perLvl.toDouble() * multiplier * 100;
      final str = total == total.roundToDouble()
          ? '${total.round()}%'
          : '${total.toStringAsFixed(1)}%';
      return AppStrings.ltr('+$str');
    }

    if (entries.length >= 4 &&
        entries.every((e) => e.key.toString().endsWith('_production'))) {
      final val = (entries.first.value as num?) ?? 0;
      return '${s.allianceAllResourcesProd} ${pct(val)}';
    }
    return entries.map((e) {
      final statName = s.stat(e.key.toString());
      final val = (e.value as num?) ?? 0;
      return '$statName ${pct(val)}';
    }).join(' · ');
  }

  Future<void> _openDonateDialog(
    BuildContext context,
    Map<String, dynamic> tech,
    Map<String, dynamic> donations,
    int used,
    int cap,
  ) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final techKey = (tech['key'] as String?) ?? '';
    final techName = s.allianceTechName(techKey);

    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => GameDialog(
        title: techName,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel, style: const TextStyle(color: AppTheme.sand)),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.allianceChooseResource,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Kit2Colors.title,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              s.allianceDonatedToday(used, cap),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.sand, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TileGrid(
              columns: 2,
              gap: 10,
              children: [
                for (final entry in donations.entries)
                  Builder(builder: (_) {
                    final m = (entry.value as Map?) ?? const {};
                    final amount = (m['amount'] as num?)?.toInt() ?? 0;
                    final xp = (m['xp'] as num?)?.toInt() ?? 0;
                    final honor = (m['honor'] as num?)?.toInt() ?? 0;
                    final resName = s.resource(entry.key);
                    return Semantics(
                      button: true,
                      label: s.amountOf(amount, resName),
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: used >= cap
                            ? null
                            : () => Navigator.of(ctx).pop(entry.key),
                        child: Opacity(
                          opacity: used >= cap ? 0.45 : 1.0,
                          child: Kit2Card(
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 56,
                                  height: 56,
                                  child: ItemTile(
                                    picture: GameArt.resource(entry.key),
                                    name: resName,
                                    rarity: GameArt.resourceRarity(entry.key),
                                    bottom: formatCount(amount),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                TwoLineName(resName, fontSize: 12),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    AppStrings.ltr('+${formatCount(xp)} XP · +${formatCount(honor)}'),
                                    style: const TextStyle(
                                      color: Kit2Colors.mine,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ],
        ),
      ),
    );

    if (chosen == null || !mounted) return;
    final res = await cubit.donateAllianceTech(
      techKey: techKey,
      resource: chosen,
    );
    if (mounted && res != null) {
      setState(() => _detail = res);
    }
  }

  Widget _buildTechScreen(BuildContext context, Map<String, dynamic> d) {
    final s = AppStrings.of(context);
    final techs = ((d['techs'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final donations = (d['donations'] as Map<String, dynamic>?) ?? const {};
    final used = (d['donations_today'] as num?)?.toInt() ?? 0;
    final cap = (d['daily_donations_cap'] as num?)?.toInt() ?? 10;

    return Kit2Screen(
      title: s.allianceTechCard,
      body: Column(
        children: [
          _pinnedErrorBar(),
          // Daily donation counter bar (no milestone chests — not on server)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Kit2Card(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.allianceDonatedToday(used, cap),
                    key: const ValueKey('alliance_donated_today_text'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Kit2Colors.title,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Kit2Bar(
                    height: 8,
                    parts: [
                      (
                        cap > 0 ? (used / cap).clamp(0.0, 1.0) : 0.0,
                        Kit2Colors.line,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
              itemCount: techs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final t = techs[i];
                final key = (t['key'] as String?) ?? '';
                final name = s.allianceTechName(key);
                final level = (t['level'] as num?)?.toInt() ?? 0;
                final maxLevel = (t['max_level'] as num?)?.toInt() ?? 5;
                final xp = (t['xp'] as num?)?.toInt() ?? 0;
                final xpNext = (t['xp_next'] as num?)?.toInt() ?? 0;
                final effect = _techEffectSummary(s, t);
                final canDonate =
                    xpNext > 0 && used < cap && donations.isNotEmpty;

                return Kit2Card(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 56,
                        height: 56,
                        child: ItemTile(
                          picture: _techPicture(key),
                          name: name,
                          rarity: GameRarity.rare,
                          cornerBadge: '$level',
                          cornerBadgeSemantic: '${s.level} $level',
                          fallbackIcon: Icons.science,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: Kit2Colors.title,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  AppStrings.ltr('$level/$maxLevel'),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.ivory,
                                  ),
                                ),
                              ],
                            ),
                            if (effect.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                effect,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Kit2Colors.mine,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            if (xpNext > 0) ...[
                              Kit2Bar(
                                height: 7,
                                parts: [
                                  (
                                    (xp / xpNext).clamp(0.0, 1.0),
                                    Kit2Colors.line,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                AppStrings.ltr('XP ${formatCount(xp)} / ${formatCount(xpNext)}'),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.sand,
                                ),
                              ),
                            ] else
                              Text(
                                s.maxLevel,
                                style: const TextStyle(
                                  color: Kit2Colors.mine,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (xpNext > 0) ...[
                        const SizedBox(width: 8),
                        GameButton(
                          key: ValueKey('alliance_donate_btn_$key'),
                          label: s.donate,
                          variant: GameButtonVariant.green,
                          height: 38,
                          onTap: canDonate
                              ? () => _openDonateDialog(
                                    context,
                                    t,
                                    donations,
                                    used,
                                    cap,
                                  )
                              : null,
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- Alliance Shop

  (String picture, GameRarity rarity, String? topBadge) _shopItemArt(
      String key) =>
      switch (key) {
        'shield_8h' => (
            GameArt.itemPicture('shield_bronze'),
            GameRarity.uncommon,
            '8h',
          ),
        'material_chest' => (
            GameArt.itemPicture('chest_small_mixed'),
            GameRarity.rare,
            '×3',
          ),
        'gem_pouch' => (
            GameArt.itemPicture('crystal'),
            GameRarity.rare,
            null,
          ),
        'universal_shard' => (
            GameArt.itemPicture('hero_shard'),
            GameRarity.legendary,
            null,
          ),
        'summon_seal' => (
            GameArt.summonSeal,
            GameRarity.epic,
            null,
          ),
        'wheat_crate' => (
            GameArt.itemPicture('bundle_wheat'),
            GameRarity.uncommon,
            '2.5K',
          ),
        'dinar_pouch' => (
            GameArt.itemPicture('chest_small_dinar'),
            GameRarity.rare,
            '1.5K',
          ),
        _ => (
            GameArt.itemPicture('gift_box'),
            GameRarity.common,
            null,
          ),
      };

  Widget _buildShopScreen(
      BuildContext context, Map<String, dynamic> d, int myHonor) {
    final s = AppStrings.of(context);
    final shop = ((d['shop'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();

    return Kit2Screen(
      title: s.allianceShopCard,
      trailing: Container(
        height: 28,
        constraints: const BoxConstraints(maxWidth: 94),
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
              GameAssetImage(
                assetPath: GameArt.itemPicture('alliance_token'),
                width: 16,
                height: 16,
                decodeWidth: 32,
                fallback: const Icon(Icons.stars,
                    size: 14, color: Kit2Colors.title),
              ),
              const SizedBox(width: 4),
              Text(
                formatCount(myHonor),
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          _pinnedErrorBar(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
              children: [
                TileGrid(
                  columns: 2,
                  gap: 10,
                  children: [
                    for (final item in shop)
                      Builder(builder: (_) {
                        final key = (item['key'] as String?) ?? '';
                        final name = s.allianceShopName(key);
                        final cost = (item['honor'] as num?)?.toInt() ?? 0;
                        final cap = (item['weekly_cap'] as num?)?.toInt();
                        final bought =
                            (item['weekly_bought'] as num?)?.toInt() ?? 0;
                        final maxed = cap != null && bought >= cap;
                        final canBuy = myHonor >= cost && !maxed;
                        final (picture, rarity, topBadge) = _shopItemArt(key);

                        Future<void> buy() async {
                          final res = await context
                              .read<CityCubit>()
                              .buyAllianceShopItem(key);
                          if (mounted && res != null) {
                            setState(() => _detail = res);
                          }
                        }

                        return Semantics(
                          button: true,
                          enabled: canBuy,
                          label: '$name · ${formatCount(cost)} ${s.honorPoints}',
                          excludeSemantics: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: canBuy ? buy : null,
                            child: Kit2Card(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 64,
                                    height: 64,
                                    child: ItemTile(
                                      picture: picture,
                                      name: name,
                                      rarity: rarity,
                                      top: topBadge == null
                                          ? null
                                          : s.itemBadge(topBadge),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  TwoLineName(
                                    name,
                                    fontSize: 12.5,
                                    color: AppTheme.ivory,
                                  ),
                                  const SizedBox(height: 4),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        GameAssetImage(
                                          assetPath: GameArt.itemPicture(
                                              'alliance_token'),
                                          width: 16,
                                          height: 16,
                                          decodeWidth: 32,
                                          fallback: const Icon(Icons.stars,
                                              size: 14,
                                              color: Kit2Colors.title),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          s.exactAmount(cost),
                                          style: TextStyle(
                                            color: myHonor >= cost
                                                ? Kit2Colors.title
                                                : Kit2Colors.theirs,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (cap != null) ...[
                                    const SizedBox(height: 3),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        s.allianceWeeklyCap(bought, cap),
                                        style: TextStyle(
                                          color: maxed
                                              ? Kit2Colors.theirs
                                              : AppTheme.sand,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    width: double.infinity,
                                    child: GameButton(
                                      key: ValueKey('alliance_shop_buy_$key'),
                                      label: s.buy,
                                      variant: GameButtonVariant.green,
                                      height: 36,
                                      onTap: canBuy ? buy : null,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmblemFrame extends StatelessWidget {
  const _EmblemFrame({required this.emblem, required this.size});

  final String emblem;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.1),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF47351B), Color(0xFF1A140B)],
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Kit2Colors.line, width: 2),
        ),
        child: GameAssetImage(
          assetPath: GameArt.emblem(emblem),
          decodeWidth: size * 2,
          fallback: Icon(
            _emblemIcon(emblem),
            size: size * 0.55,
            color: Kit2Colors.title,
          ),
        ),
      );
}

class _LatestEventStrip extends StatelessWidget {
  const _LatestEventStrip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF184A2C), Color(0xFF123822)],
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xAA4EBE6B)),
        ),
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFFD5FFD9),
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

class _HubPictureTile extends StatelessWidget {
  const _HubPictureTile({
    super.key,
    required this.picture,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.count = 0,
  });

  final String picture;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          PictureCard(
            picture: picture,
            title: title,
            lines: [subtitle],
            onTap: onTap,
          ),
          if (count > 0)
            PositionedDirectional(
              top: 6,
              end: 6,
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 24),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD32F2F),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: const Color(0xAAFFFFFF)),
                  ),
                  child: Text(
                    count > 99 ? '99+' : '$count',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
}

class _SelectablePill extends StatelessWidget {
  const _SelectablePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: 44,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: selected
                  ? const Color(0xFF283D60)
                  : const Color(0xCC0D1626),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? Kit2Colors.line : const Color(0x55D9A441),
                width: selected ? 1.8 : 1,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: selected ? Kit2Colors.title : AppTheme.ivory,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      );
}

class _RankGroupHeader extends StatelessWidget {
  const _RankGroupHeader({
    required this.rank,
    required this.title,
    required this.count,
  });

  final int rank;
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) => Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: AlignmentDirectional.centerStart,
            end: AlignmentDirectional.centerEnd,
            colors: [
              Color(0x52D9A441),
              Color(0x22D9A441),
              Color(0x110B1526),
            ],
          ),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0x55D9A441)),
        ),
        child: Row(
          children: [
            GameAssetImage(
              assetPath: GameArt.rank('r$rank'),
              width: 24,
              height: 24,
              decodeWidth: 48,
              fallback: Text(
                'R$rank',
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Text(
              '$count',
              style: const TextStyle(
                color: Kit2Colors.title,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      );
}

class _FixedBottomButton extends StatelessWidget {
  const _FixedBottomButton({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: const BoxDecoration(
          color: Color(0xF2080E18),
          border: Border(top: BorderSide(color: Color(0x88D9A441))),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(width: double.infinity, child: child),
        ),
      );
}

/// Night 3 / stage 7: the donation ranking, with the player's row and the alliance total pinned.
class DonationsPanel extends StatefulWidget {
  const DonationsPanel({
    super.key,
    required this.weekTab,
    required this.onTab,
  });

  final bool weekTab;
  final ValueChanged<bool> onTab;

  @override
  State<DonationsPanel> createState() => DonationsPanelState();
}

class DonationsPanelState extends State<DonationsPanel> {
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
      final data = await context.read<CityCubit>().fetchAllianceDonations();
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

  List<Map<String, dynamic>> get _rows {
    final key = widget.weekTab ? 'week' : 'total';
    return ((_data?[key] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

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

    final rows = _rows;
    final me = (_data?['me'] as Map?) ?? const {};
    final myAmount = (me[widget.weekTab ? 'week' : 'total'] as num?)?.toInt() ?? 0;
    final total = rows.fold<int>(
        0, (sum, row) => sum + ((row['amount'] as num?)?.toInt() ?? 0));
    final recordedFrom = _data?['recorded_from'] as String?;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: GameButton(
                key: const ValueKey('donations_tab_week'),
                label: s.allianceDonationsWeek,
                variant: widget.weekTab
                    ? GameButtonVariant.green
                    : GameButtonVariant.gold,
                height: 36,
                onTap: () => widget.onTab(true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GameButton(
                key: const ValueKey('donations_tab_total'),
                label: s.allianceDonationsTotal,
                variant: widget.weekTab
                    ? GameButtonVariant.gold
                    : GameButtonVariant.green,
                height: 36,
                onTap: () => widget.onTab(false),
              ),
            ),
          ],
        ),
        if (widget.weekTab && recordedFrom != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              s.allianceDonationsSince(recordedFrom),
              style: const TextStyle(fontSize: 11, color: AppTheme.sand),
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Text(
                    s.allianceDonationsNone,
                    style: const TextStyle(color: AppTheme.sand),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 8),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 4),
                  itemBuilder: (_, i) {
                    final row = rows[i];
                    final isMe = (row['city_id'] as num?)?.toInt() ==
                        (me['city_id'] as num?)?.toInt();
                    return _DonationRow(
                      rank: i + 1,
                      name: (row['name'] as String?) ?? '',
                      amount: (row['amount'] as num?)?.toInt() ?? 0,
                      highlight: isMe,
                    );
                  },
                ),
        ),
        const Divider(height: 1),
        _DonationRow(
          key: const ValueKey('donations_pinned_me'),
          rank: 0,
          name: s.allianceDonationsMe,
          amount: myAmount,
          highlight: true,
        ),
        _DonationRow(
          key: const ValueKey('donations_pinned_total'),
          rank: 0,
          name: s.allianceDonationsAll,
          amount: total,
          highlight: false,
        ),
      ],
    );
  }
}

class _DonationRow extends StatelessWidget {
  const _DonationRow({
    super.key,
    required this.rank,
    required this.name,
    required this.amount,
    required this.highlight,
  });

  final int rank;
  final String name;
  final int amount;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: highlight ? const Color(0x223F7D46) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            if (rank > 0)
              SizedBox(
                width: 24,
                child: Text(
                  AppStrings.ltr('$rank'),
                  style: const TextStyle(fontSize: 12, color: AppTheme.sand),
                ),
              ),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.ivory,
                  fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            Text(
              formatCount(amount),
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.ivory,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
}
