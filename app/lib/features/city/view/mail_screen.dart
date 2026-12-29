import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/battle_report_view.dart';
import '../data/guide_step.dart';
import '../data/mail.dart';
import 'battle_screen.dart';
import 'count_badge.dart';
import 'guide_spotlight.dart';
import 'reward_dialog.dart';
import 'troop_count_field.dart';
import 'world_map_screen.dart';

/// Opens the player's Mailbox (Battle reports, Scout reports, System letters).
Future<void> showMailScreen(
  BuildContext context, {
  MailCategory initialTab = MailCategory.battle,
  int? battleReportId,
}) {
  final cubit = context.read<CityCubit>()..clearActionError();
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: MailScreen(
          initialTab: initialTab,
          battleReportId: battleReportId,
        ),
      ),
    ),
  );
}

class MailScreen extends StatefulWidget {
  const MailScreen({
    super.key,
    this.initialTab = MailCategory.battle,
    this.battleReportId,
  });

  final MailCategory initialTab;

  /// Opens this battle's report straight away.
  final int? battleReportId;

  @override
  State<MailScreen> createState() => _MailScreenState();
}

class _MailScreenState extends State<MailScreen> {
  late MailCategory _tab = widget.initialTab;
  MailboxData? _mailbox;
  bool _loading = true;
  bool _acting = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    await _reload();
    final reportId = widget.battleReportId;
    if (reportId != null && mounted) await _openReport(reportId);
  }

  /// The mailbox lists only the newest mails, so an older report is asked for by id.
  Future<void> _openReport(int reportId) async {
    final s = AppStrings.of(context);
    void notice(String text) => ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text),
        backgroundColor: const Color(0xFFB33A2E),
      ));

    MailItem? find(MailboxData? box) =>
        box?.mails.where((m) => m.battleReportId == reportId).firstOrNull;

    var mail = find(_mailbox);
    if (mail == null) {
      try {
        mail = find(await context
            .read<CityCubit>()
            .fetchMail(battleReportId: reportId));
      } catch (e) {
        if (!mounted) return;
        notice(e is ApiException
            ? s.error(e.code, network: e.isNetwork)
            : s.error(null, network: true));
        return;
      }
      if (!mounted) return;
    }
    if (mail == null) {
      notice(s.mailReportGone);
      return;
    }
    await _openMail(mail);
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final data = await context.read<CityCubit>().fetchMail();
      if (!mounted) return;
      setState(() {
        _mailbox = data;
        _loading = false;
        // The guide's letter may sit under another tab than the one opened.
        final toRead = _guidedMail;
        if (toRead != null) _tab = toRead.category;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  /// The letter the new-player guide asks to open.
  MailItem? get _guidedMail {
    if (!GuideStep.waitsAt(context.read<CityCubit>().state.city, 'mail')) {
      return null;
    }
    final unread = (_mailbox?.mails ?? const <MailItem>[])
        .where((m) => !m.isRead)
        .toList();
    return unread.where((m) => m.category == _tab).firstOrNull ??
        unread.firstOrNull;
  }

  List<MailItem> get _filtered =>
      (_mailbox?.mails ?? const []).where((m) => m.category == _tab).toList();

  Future<void> _openMail(MailItem mail) async {
    var current = mail;
    if (!mail.isRead) {
      final unread = await context.read<CityCubit>().markMailRead(mail.id);
      if (mounted && _mailbox != null) {
        final now = DateTime.now().toUtc();
        current = mail.copyWith(readAt: now);
        setState(() {
          _mailbox = MailboxData(
            mails: [
              for (final m in _mailbox!.mails) m.id == mail.id ? current : m,
            ],
            unread: unread ?? _mailbox!.unread,
            unclaimedCount: _mailbox!.unclaimedCount,
          );
        });
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => _MailDetailDialog(
        mail: current,
        onClaim: current.isClaimable
            ? () async {
                Navigator.of(dialogCtx).pop();
                await _claimOne(current);
              }
            : null,
        onDelete: () async {
          Navigator.of(dialogCtx).pop();
          await _deleteOne(current);
        },
        onReplay: current.category == MailCategory.battle &&
                ((current.data['round_log'] as List?)?.isNotEmpty ?? false)
            ? () {
                Navigator.of(dialogCtx).pop();
                showBattlePlaybackDialog(context, current.data);
              }
            : null,
        onJumpToMap: current.category == MailCategory.scout &&
                current.data['x'] is num &&
                current.data['y'] is num
            ? () {
                final x = (current.data['x'] as num).toInt();
                final y = (current.data['y'] as num).toInt();
                Navigator.of(dialogCtx).pop();
                Navigator.of(context).pop();
                showWorldMapScreen(context, initialX: x, initialY: y);
              }
            : null,
      ),
    );
  }

  Future<void> _claimOne(MailItem mail) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await context.read<CityCubit>().claimMail(mail.id);
      if (mounted) await _reload();
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _claimAll() async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await context.read<CityCubit>().claimAllMail();
      if (mounted) await _reload();
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _markAllRead() async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await context.read<CityCubit>().markAllMailRead(category: _tab.key);
      if (mounted) await _reload();
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _deleteOne(MailItem mail) async {
    if (_acting) return;
    if (mail.isClaimable) {
      final s = AppStrings.of(context);
      final ok = await confirmAction(
        context,
        title: s.mailDeleteUnclaimedTitle,
        message: s.mailDeleteUnclaimedBody,
        confirmLabel: s.mailDelete,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _acting = true);
    try {
      await context.read<CityCubit>().deleteMail(mail.id);
      if (mounted) await _reload();
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  String _tabLabel(AppStrings s, MailCategory cat, int unread) {
    final base = switch (cat) {
      MailCategory.battle => s.mailTabBattle,
      MailCategory.scout => s.mailTabScout,
      MailCategory.system => s.mailTabSystem,
    };
    return unread > 0 ? '$base ($unread)' : base;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final unread = _mailbox?.unread ?? const MailUnreadCounts();
    final unclaimed = _mailbox?.unclaimedCount ?? 0;
    final items = _filtered;
    final tabUnread = unread.forCategory(_tab);
    final guidedMail = _guidedMail;

    return GameScreenScaffold(
      bgKey: 'events',
      scrimOpacity: 0.36,
      useSafeArea: false,
      body: BlocListener<CityCubit, CityState>(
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
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Color(0x44D9A441))),
                ),
                child: Row(
                  children: [
                    GameCloseButton(
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Center(
                        child: CountBadge(
                          count: unread.total,
                          child: GameTitleRibbon(
                            title: s.mailTitle,
                            height: 46,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 46),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // Tabs
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: GameTabs<MailCategory>(
                  current: _tab,
                  items: [
                    (
                      MailCategory.battle,
                      _tabLabel(s, MailCategory.battle, unread.battle),
                      Icons.military_tech,
                    ),
                    (
                      MailCategory.scout,
                      _tabLabel(s, MailCategory.scout, unread.scout),
                      Icons.visibility,
                    ),
                    (
                      MailCategory.system,
                      _tabLabel(s, MailCategory.system, unread.system),
                      Icons.mail_outline,
                    ),
                  ],
                  onChanged: (t) => setState(() => _tab = t),
                ),
              ),
              if (unclaimed > 0 || tabUnread > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
                  child: Row(
                    children: [
                      if (unclaimed > 0)
                        Expanded(
                          child: GameButton(
                            label: '${s.mailClaimAll} ($unclaimed)',
                            icon: Icons.card_giftcard,
                            variant: GameButtonVariant.green,
                            height: 42,
                            busy: _acting,
                            onTap: _acting ? null : _claimAll,
                          ),
                        ),
                      if (unclaimed > 0 && tabUnread > 0)
                        const SizedBox(width: 8),
                      if (tabUnread > 0)
                        Expanded(
                          child: GameButton(
                            label: s.mailMarkAllRead,
                            icon: Icons.done_all,
                            variant: GameButtonVariant.gold,
                            height: 42,
                            busy: _acting,
                            onTap: _acting ? null : _markAllRead,
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              // Mail list
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(color: AppTheme.gold),
                      )
                    : items.isEmpty
                        ? Center(
                            child: GamePanel(
                              margin: const EdgeInsets.all(20),
                              padding: const EdgeInsetsDirectional.all(28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.mark_email_read_outlined,
                                      size: 40, color: AppTheme.sand),
                                  const SizedBox(height: 10),
                                  Text(
                                    s.mailEmpty,
                                    textAlign: TextAlign.center,
                                    style:
                                        const TextStyle(color: AppTheme.sand),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(10, 4, 10, 18),
                            itemCount: items.length,
                            itemBuilder: (_, i) => GuideSpotlight(
                              active: items[i].id == guidedMail?.id,
                              circular: false,
                              arrowOnTop: false,
                              child: _MailCard(
                                mail: items[i],
                                onTap: () => _openMail(items[i]),
                                onDelete: () => _deleteOne(items[i]),
                              ),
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

class _MailCard extends StatelessWidget {
  const _MailCard({
    required this.mail,
    required this.onTap,
    required this.onDelete,
  });

  final MailItem mail;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final title = _mailTitle(s, mail);
    final subtitle = _mailSubtitle(s, mail);
    final expiry = _expiryLabel(s, mail.expiresAt);

    return GameListCard(
      highlight: !mail.isRead,
      onTap: onTap,
      leading: _leadingIcon(mail),
      title: Row(
        children: [
          if (!mail.isRead) ...[
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFE05246),
              ),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (subtitle.isNotEmpty)
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (mail.isClaimable)
                _Pill(
                  text: s.mailAttachmentsTag,
                  color: const Color(0xFF42A866),
                )
              else if (mail.hasAttachments && mail.isClaimed)
                _Pill(
                  text: s.mailClaimed,
                  color: AppTheme.sand,
                ),
              Text(
                expiry,
                style: TextStyle(
                  color: AppTheme.sand.withValues(alpha: 0.78),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ],
      ),
      trailing: IconButton(
        tooltip: s.mailDelete,
        icon: const Icon(Icons.delete_outline, color: Color(0xFFFF9A90)),
        onPressed: onDelete,
      ),
    );
  }

  Widget _leadingIcon(MailItem mail) {
    if (mail.category == MailCategory.battle) {
      final view = BattleReportView(mail.data);
      final color = view.won
          ? const Color(0xFF63BD69)
          : view.draw
              ? AppTheme.gold
              : const Color(0xFFE06D6D);
      return Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: 0.18),
          border: Border.all(color: color, width: 1.4),
        ),
        child: Icon(
          view.won
              ? Icons.emoji_events
              : view.draw
                  ? Icons.balance
                  : Icons.shield_outlined,
          color: color,
          size: 22,
        ),
      );
    }

    if (mail.category == MailCategory.scout) {
      return Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF2D769C).withValues(alpha: 0.22),
          border: Border.all(color: const Color(0xFF5CE1E6), width: 1.3),
        ),
        child: const Icon(Icons.visibility, color: Color(0xFF5CE1E6), size: 22),
      );
    }

    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.gold.withValues(alpha: 0.18),
        border: Border.all(color: AppTheme.gold, width: 1.3),
      ),
      child: Icon(
        mail.isClaimable ? Icons.card_giftcard : Icons.mail_outline,
        color: AppTheme.gold,
        size: 22,
      ),
    );
  }
}

class _MailDetailDialog extends StatelessWidget {
  const _MailDetailDialog({
    required this.mail,
    this.onClaim,
    required this.onDelete,
    this.onReplay,
    this.onJumpToMap,
  });

  final MailItem mail;
  final VoidCallback? onClaim;
  final VoidCallback onDelete;
  final VoidCallback? onReplay;
  final VoidCallback? onJumpToMap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final actions = <Widget>[
      if (onClaim != null)
        GameButton(
          label: s.mailClaim,
          icon: Icons.card_giftcard,
          variant: GameButtonVariant.green,
          onTap: onClaim,
        ),
      if (onReplay != null)
        GameButton(
          label: s.mailReplayRounds,
          icon: Icons.play_arrow,
          variant: GameButtonVariant.gold,
          onTap: onReplay,
        ),
      if (onJumpToMap != null)
        GameButton(
          label: s.mailViewOnMap,
          icon: Icons.public,
          variant: GameButtonVariant.gold,
          onTap: onJumpToMap,
        ),
      Row(
        children: [
          Expanded(
            child: GameButton(
              label: s.mailDelete,
              icon: Icons.delete_outline,
              variant: GameButtonVariant.red,
              height: 42,
              onTap: onDelete,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GameButton(
              label: s.ok,
              variant: GameButtonVariant.gold,
              height: 42,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    ];

    return GameDialog(
      title: _mailTitle(s, mail),
      actions: actions,
      child: switch (mail.category) {
        MailCategory.battle => _BattleMailBody(mail: mail),
        MailCategory.scout => _ScoutMailBody(mail: mail),
        MailCategory.system => _SystemMailBody(mail: mail),
      },
    );
  }
}

class _BattleMailBody extends StatelessWidget {
  const _BattleMailBody({required this.mail});

  final MailItem mail;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final view = BattleReportView(mail.data);
    final mySide = view.isDefender ? 'defender' : 'attacker';
    final reasons = ((mail.data['reasons'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final atk = (mail.data['attacker'] as Map?) ?? const {};
    final def = (mail.data['defender'] as Map?) ?? const {};
    final atkName =
        (mail.data['attacker_name'] as String?) ?? s.mailAttackerSide;
    final defRaw = (mail.data['defender_name'] as String?) ?? view.targetLabel;
    final defName =
        mail.data['mode'] == 'pve' ? s.battleTarget(defRaw) : defRaw;
    // In a rally the report's own loot is everyone's together; the player gets a share.
    final share = mail.data['rally_participant'] as Map?;
    final teamLoot = share == null ? const <String, int>{} : view.loot;
    final loot =
        share == null ? view.loot : BattleReportView.lootOf(share['loot']);
    final matLoot = ((share == null
            ? mail.data['materials_loot']
            : share['materials']) as List?) ??
        const [];
    final gemLoot =
        ((share == null ? mail.data['gems_loot'] : share['gems']) as List?) ??
            const [];
    final xpGained = share == null
        ? view.xpGained
        : (share['xp'] as num?)?.toInt() ?? 0;
    // A rally share comes as stacks; older reports list one entry per piece.
    int pieces(List items) => share == null
        ? items.length
        : items.whereType<Map>().fold(
            0, (sum, e) => sum + ((e['quantity'] as num?)?.toInt() ?? 1));
    final rewardCapped = share?['reward_capped'] == true;
    final atkHero = mail.data['attacker_hero_key'] as String?;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 112,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                GameAssetImage(
                  assetPath: GameAssetImage.reportBannerFor(
                    outcome: view.outcome,
                    isRally: mail.data['rally_id'] != null,
                    isDefender: mySide == 'defender',
                    hasSiege: ((mail.data['attacker_initial'] as Map?)?['siege']
                                is Map &&
                            ((mail.data['attacker_initial'] as Map)['siege']
                                    as Map)
                                .isNotEmpty) ||
                        ((mail.data['attacker_initial'] as Map?)?['siege']
                                is num &&
                            ((mail.data['attacker_initial'] as Map)['siege']
                                    as num) >
                                0),
                  ),
                  fit: BoxFit.cover,
                  fallback: Container(
                    color: const Color(0x550A131E),
                    child: Icon(
                      view.won ? Icons.emoji_events : Icons.shield_outlined,
                      size: 48,
                      color: AppTheme.gold,
                    ),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0xCC091018)],
                    ),
                  ),
                ),
                PositionedDirectional(
                  bottom: 8,
                  start: 12,
                  end: 12,
                  child: Text(
                    s.get(view.outcome),
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      shadows: [Shadow(color: Colors.black, blurRadius: 6)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (reasons.isNotEmpty) ...[
          Text(
            s.mailBattleReasons,
            style: const TextStyle(
              color: Color(0xFFF3CF7A),
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in reasons)
                _Pill(
                  text: s.battleReasonText(r, mySide),
                  color: (r['favored'] == mySide)
                      ? const Color(0xFF63BD69)
                      : (r['code'] == 'even_match')
                          ? AppTheme.gold
                          : const Color(0xFFFF9A90),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Text(
          s.mailArmiesAndLosses,
          style: const TextStyle(
            color: Color(0xFFF3CF7A),
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 6),
        _ArmySummaryBox(
          role: s.mailAttackerSide,
          name: atkName,
          side: atk,
          heroKey: atkHero,
          accent: const Color(0xFF63BD69),
        ),
        const SizedBox(height: 8),
        _ArmySummaryBox(
          role: s.mailDefenderSide,
          name: defName,
          side: def,
          heroKey: mail.data['defender_hero_key'] as String?,
          accent: const Color(0xFFE06D6D),
        ),
        if (mail.data['defense_line'] case final Map defLine) ...[
          const SizedBox(height: 8),
          GamePanel.card(
            child: Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                Text(
                  '${s.defenseLineFighting}: ${AppStrings.ltr(s.compactAmount((defLine['fighting_total'] as num?)?.toInt() ?? 0))}',
                  key: const ValueKey('mail_defense_line_fighting'),
                  style: const TextStyle(
                    color: AppTheme.gold,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                Text(
                  '${s.defenseLineReserve}: ${AppStrings.ltr(s.compactAmount((defLine['reserve_total'] as num?)?.toInt() ?? 0))}',
                  key: const ValueKey('mail_defense_line_reserve'),
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (mail.data['rally_participant'] case final Map rallyPart) ...[
          const SizedBox(height: 8),
          _ArmySummaryBox(
            role: s.rallyParticipantReportTitle,
            name: atkName,
            side: rallyPart,
            accent: AppTheme.gold,
          ),
        ],
        if (mail.data['ally_reinforcement'] case final Map allyReinf) ...[
          const SizedBox(height: 8),
          _ArmySummaryBox(
            role: s.reinforceAllyBattleLosses,
            name: (allyReinf['reinforced_city_name'] as String?) ?? defName,
            side: allyReinf,
            accent: const Color(0xFF4CA8E0),
          ),
        ],
        if (loot.isNotEmpty ||
            matLoot.isNotEmpty ||
            gemLoot.isNotEmpty ||
            xpGained > 0) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                share != null
                    ? s.rallyYourShare
                    : (view.isDefender ? s.lootLost : s.lootGained),
                key: share != null ? const ValueKey('mail_rally_share') : null,
                style: const TextStyle(
                  color: AppTheme.sand,
                  fontWeight: FontWeight.w700,
                ),
              ),
              for (final e in loot.entries)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ResourceIcon(e.key),
                    const SizedBox(width: 4),
                    Text(
                      AppStrings.ltr(
                          '${view.isDefender ? '−' : '+'}${s.compactAmount(e.value)}'),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: view.isDefender
                            ? const Color(0xFFFF9A90)
                            : const Color(0xFF8FCB92),
                      ),
                    ),
                  ],
                ),
              if (xpGained > 0)
                Text(
                  AppStrings.ltr('+${s.exactAmount(xpGained)} XP'),
                  style: const TextStyle(
                    color: Color(0xFF8FCB92),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              if (matLoot.isNotEmpty)
                Text(
                  '${s.randomMaterials} ×${pieces(matLoot)}',
                  style: const TextStyle(
                    color: Color(0xFFF3CF7A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              if (gemLoot.isNotEmpty)
                Text(
                  '${s.randomGems} ×${pieces(gemLoot)}',
                  style: const TextStyle(
                    color: Color(0xFF5CE1E6),
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ],
        if (rewardCapped) ...[
          const SizedBox(height: 8),
          Text(
            s.rallyRewardCapped,
            key: const ValueKey('mail_rally_reward_capped'),
            style: const TextStyle(
              color: Color(0xFFFFB085),
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ],
        if (teamLoot.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            key: const ValueKey('mail_rally_total_loot'),
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                s.rallyTotalLoot,
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
              for (final e in teamLoot.entries)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ResourceIcon(e.key),
                    const SizedBox(width: 4),
                    Text(
                      AppStrings.ltr(s.compactAmount(e.value)),
                      style:
                          const TextStyle(color: AppTheme.sand, fontSize: 12),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ArmySummaryBox extends StatelessWidget {
  const _ArmySummaryBox({
    required this.role,
    required this.name,
    required this.side,
    required this.accent,
    this.heroKey,
  });

  final String role;
  final String name;
  final Map side;
  final Color accent;
  final String? heroKey;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final formation = (side['formation'] as String?) ?? 'balanced';
    final initial = (side['initial_total'] as num?)?.toInt() ?? 0;
    final remaining = (side['remaining_total'] as num?)?.toInt() ?? 0;
    final wounded = (side['wounded_total'] as num?)?.toInt() ?? 0;
    final dead = (side['dead_total'] as num?)?.toInt() ?? 0;
    final stacks = ((side['stacks'] as List?) ?? const []).whereType<Map>();

    return Container(
      padding: const EdgeInsetsDirectional.all(10),
      decoration: BoxDecoration(
        color: const Color(0x550A131E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$role · $name',
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              Text(
                s.formationName(formation),
                style: const TextStyle(color: AppTheme.sand, fontSize: 11.5),
              ),
            ],
          ),
          if (heroKey != null && heroKey!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              '${s.get('hero')}: ${s.hero(heroKey!)}',
              style: const TextStyle(color: Color(0xFFF3CF7A), fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            '${s.mailInitial}: ${s.compactAmount(initial)} · ${s.mailRemaining}: ${s.compactAmount(remaining)} · ${s.woundedLabel}: ${s.compactAmount(wounded)} · ${s.deadLabel}: ${s.compactAmount(dead)}',
            style: const TextStyle(color: AppTheme.ivory, fontSize: 11.5),
          ),
          if (stacks.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 2,
              children: [
                for (final st in stacks)
                  Text(
                    '${s.troop((st['type'] as String?) ?? 'infantry')} T${st['tier'] ?? 1}: ${formatCount((st['remaining'] as num?)?.toInt() ?? 0)}/${formatCount((st['initial'] as num?)?.toInt() ?? 0)}',
                    style: const TextStyle(color: AppTheme.sand, fontSize: 11),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ScoutMailBody extends StatelessWidget {
  const _ScoutMailBody({required this.mail});

  final MailItem mail;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final d = mail.data;
    final res = (d['resources'] as Map?) ?? const {};
    final troops = (d['troops_detail'] as List?)?.whereType<Map>().toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 92,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                GameAssetImage(
                  assetPath: GameAssetImage.reportBanner('scout'),
                  fit: BoxFit.cover,
                  fallback: Container(
                    color: const Color(0x550A131E),
                    child: const Icon(
                      Icons.visibility,
                      size: 40,
                      color: Color(0xFF5CE1E6),
                    ),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0xCC091018)],
                    ),
                  ),
                ),
                PositionedDirectional(
                  bottom: 8,
                  start: 12,
                  end: 12,
                  child: Text(
                    'X ${d['x'] ?? 0} · Y ${d['y'] ?? 0}',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      color: Color(0xFF5CE1E6),
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      shadows: [Shadow(color: Colors.black, blurRadius: 6)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        _FactLine(s.palaceLevel, '${d['palace_level'] ?? 1}'),
        _FactLine(s.power, s.compactAmount((d['power'] as num?) ?? 0)),
        _FactLine(
            s.totalTroops, s.compactAmount((d['total_troops'] as num?) ?? 0)),
        if (d.containsKey('reinforcement_troops'))
          _FactLine(
            s.scoutReinforcementTroops,
            s.compactAmount((d['reinforcement_troops'] as num?) ?? 0),
          ),
        if (res.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            s.mailScoutResources,
            style: const TextStyle(
              color: Color(0xFFF3CF7A),
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              for (final e in res.entries)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ResourceIcon('${e.key}'),
                    const SizedBox(width: 4),
                    Text(
                      s.compactAmount((e.value as num?) ?? 0),
                      style: const TextStyle(
                        color: AppTheme.ivory,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        Text(
          s.mailScoutTroops,
          style: const TextStyle(
            color: Color(0xFFF3CF7A),
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 4),
        if (troops == null)
          Text(
            s.mailScoutWatchtowerHint,
            style: const TextStyle(color: AppTheme.sand, fontSize: 12),
          )
        else if (troops.isEmpty)
          Text(
            s.noTroopsYet,
            style: const TextStyle(color: AppTheme.sand, fontSize: 12),
          )
        else
          for (final t in troops)
            _FactLine(
              '${s.troop((t['type'] as String?) ?? 'infantry')} T${t['tier'] ?? 1}',
              s.compactAmount((t['count'] as num?) ?? 0),
            ),
      ],
    );
  }
}

class _SystemMailBody extends StatelessWidget {
  const _SystemMailBody({required this.mail});

  final MailItem mail;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final body = mail.bodyKey != null && mail.bodyKey!.isNotEmpty
        ? s.get(mail.bodyKey!)
        : (mail.body ?? '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (body.isNotEmpty) ...[
          Text(
            body,
            style: const TextStyle(color: AppTheme.ivory, height: 1.45),
          ),
          const SizedBox(height: 12),
        ],
        if (mail.hasAttachments && mail.attachments.isNotEmpty) ...[
          RewardLines(reward: mail.attachments),
          if (mail.isClaimed) ...[
            const SizedBox(height: 8),
            Text(
              s.mailClaimed,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF63BD69),
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _FactLine extends StatelessWidget {
  const _FactLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: const TextStyle(color: AppTheme.sand)),
            ),
            Text(
              value,
              style: const TextStyle(
                color: AppTheme.ivory,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 8,
          vertical: 2,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.55)),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

String _mailTitle(AppStrings s, MailItem mail) {
  if (mail.category == MailCategory.battle && mail.titleKey != null) {
    final target =
        mail.data['mode'] == 'pve' ? s.battleTarget(mail.title) : mail.title;
    return s.fill(mail.titleKey!, target);
  }
  if (mail.category == MailCategory.scout && mail.titleKey != null) {
    return s.fill(mail.titleKey!, mail.title);
  }
  if (mail.titleKey != null && mail.titleKey!.isNotEmpty) {
    return s.get(mail.titleKey!);
  }
  return mail.title;
}

String _mailSubtitle(AppStrings s, MailItem mail) {
  if (mail.category == MailCategory.battle) {
    final view = BattleReportView(mail.data);
    final mySide = view.isDefender ? 'defender' : 'attacker';
    final reasons = ((mail.data['reasons'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => s.battleReasonText(Map<String, dynamic>.from(e), mySide))
        .toList();
    final losses =
        '${s.woundedLabel}: ${s.compactAmount(view.myWounded)} · ${s.deadLabel}: ${s.compactAmount(view.myDead)}';
    return reasons.isNotEmpty ? '${reasons.first}\n$losses' : losses;
  }
  if (mail.category == MailCategory.scout) {
    final d = mail.data;
    return 'X ${d['x'] ?? 0} · Y ${d['y'] ?? 0} · ${s.power}: ${s.compactAmount((d['power'] as num?) ?? 0)}';
  }
  if (mail.bodyKey != null && mail.bodyKey!.isNotEmpty) {
    return s.get(mail.bodyKey!);
  }
  return mail.body ?? '';
}

String _expiryLabel(AppStrings s, DateTime expiresAt) {
  final days = expiresAt.difference(DateTime.now().toUtc()).inDays;
  return days <= 0 ? s.mailExpiresToday : s.mailExpiresInDays(days);
}
