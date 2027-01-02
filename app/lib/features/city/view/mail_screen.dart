import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/city_cubit.dart';
import '../data/battle_report_view.dart';
import '../data/guide_step.dart';
import '../data/mail.dart';
import 'battle_report_screen.dart';
import 'revenge_screen.dart';
import 'guide_spotlight.dart';
import 'mail_text.dart';
import 'reward_dialog.dart';
import 'scout_report_screen.dart';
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
  ({String key, int done, int total})? _bulkProgress;

  /// Letters ticked for reading or deleting together.
  final _selected = <int>{};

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

  /// Why the letters could not be loaded.
  ApiException? _error;

  /// Counts the loads, so a slow answer for a tab already left is dropped.
  int _loadSeq = 0;

  Future<void> _reload() async {
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    // The server keeps favourites of any age; the other tabs share the newest mails.
    final starred = _tab == MailCategory.starred;
    try {
      final data = await context
          .read<CityCubit>()
          .fetchMail(category: starred ? MailCategory.starred.key : null);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _mailbox = data;
        _loading = false;
        _selected.clear();
        // The guide's letter may sit under another tab than the one opened.
        final toRead = starred ? null : _guidedMail;
        if (toRead != null) _tab = toRead.category;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = ApiException.of(e);
        _loading = false;
      });
    }
  }

  void _selectTab(MailCategory tab) {
    if (_acting || tab == _tab) return;
    final otherList =
        tab == MailCategory.starred || _tab == MailCategory.starred;
    setState(() {
      _tab = tab;
      _selected.clear();
    });
    if (otherList) _reload();
  }

  DateTime get _now =>
      context.read<CityCubit>().state.now ?? DateTime.now().toUtc();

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

  List<MailItem> get _filtered {
    final all = _mailbox?.mails ?? const <MailItem>[];
    // The server already filtered the favourites list, and those mails keep their own category.
    if (_tab == MailCategory.starred) return all.toList();
    return all.where((m) => m.category == _tab).toList();
  }

  /// Star or unstar one mail (night 3, stage 2).
  Future<void> _starOne(int mailId) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final mail = (_mailbox?.mails ?? const <MailItem>[])
        .where((m) => m.id == mailId)
        .firstOrNull;
    if (mail == null) return;

    setState(() => _acting = true);
    try {
      final starred = mail.starredAt == null;
      await cubit.starMail(mailId, starred: starred);
      await _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(e is ApiException
              ? s.error(e.code, network: e.isNetwork)
              : s.error(null, network: true)),
          backgroundColor: const Color(0xFFB33A2E),
        ));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  /// Share one battle report with the alliance chat (night 3, stage 2).
  Future<void> _shareOne(int mailId) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();

    setState(() => _acting = true);
    try {
      await cubit.shareMail(mailId);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.mailShared)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(e is ApiException
              ? s.error(e.code, network: e.isNetwork)
              : s.error(null, network: true)),
          backgroundColor: const Color(0xFFB33A2E),
        ));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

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
            sections: _mailbox!.sections,
          );
        });
      }
    }
    if (!mounted) return;
    final now = _now;
    final nav = Navigator.of(context);
    void delete() {
      nav.pop();
      _deleteOne(current);
    }

    final claim = current.isClaimable(now)
        ? () {
            nav.pop();
            _claimOne(current);
          }
        : null;
    if (current.category == MailCategory.system) {
      await showDialog<void>(
        context: context,
        builder: (_) =>
            _LetterDialog(mail: current, onClaim: claim, onDelete: delete),
      );
      return;
    }
    final at = current.category == MailCategory.scout
        ? current.data
        : current.data[current.data['side'] == 'defender'
            ? 'attacker_coords'
            : 'defender_coords'];
    final x = at is Map ? at['x'] : null, y = at is Map ? at['y'] : null;
    final showOnMap = x is num && y is num
        ? () {
            nav
              ..pop()
              ..pop();
            showWorldMapScreen(context,
                initialX: x.toInt(), initialY: y.toInt());
          }
        : null;
    await nav.push<void>(gamePageRoute(
      builder: (_) => current.category == MailCategory.scout
          ? ScoutReportScreen(
              mail: current,
              now: now,
              onDelete: delete,
              onShowOnMap: showOnMap,
            )
          : BattleReportScreen(
              mail: current,
              now: now,
              onDelete: delete,
              onClaim: claim,
              onShowOnMap: showOnMap,
            ),
    ));
  }

  /// Who attacked me; "show on map" leaves the mailbox and opens the map there.
  void _openRevenge() {
    final cubit = context.read<CityCubit>();
    final nav = Navigator.of(context);
    nav.push(MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: RevengeScreen(
          onShowOnMap: (x, y) {
            nav
              ..pop()
              ..pop();
            showWorldMapScreen(context, initialX: x, initialY: y);
          },
        ),
      ),
    ));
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

  /// Everything in this tab, or only what is ticked.
  Future<void> _markRead() async {
    if (_acting) return;
    final ticked = _ticked;
    final unreadTicked = ticked.where((m) => !m.isRead).toList();
    if (ticked.isNotEmpty && unreadTicked.isEmpty) {
      setState(() => _selected.clear());
      return;
    }
    final showProgress = unreadTicked.length > 1;
    setState(() {
      _acting = true;
      _bulkProgress = showProgress
          ? (key: 'log_reading_progress', done: 0, total: unreadTicked.length)
          : null;
    });
    final cubit = context.read<CityCubit>();
    try {
      if (ticked.isEmpty) {
        await cubit.markAllMailRead(category: _tab.key);
      } else {
        for (var i = 0; i < unreadTicked.length; i++) {
          if (!mounted) return;
          if (await cubit.markMailRead(unreadTicked[i].id) == null) break;
          if (showProgress && mounted) {
            setState(() => _bulkProgress = (
                  key: 'log_reading_progress',
                  done: i + 1,
                  total: unreadTicked.length,
                ));
          }
        }
      }
      if (mounted) await _reload();
    } finally {
      if (mounted) {
        setState(() {
          _acting = false;
          _bulkProgress = null;
        });
      }
    }
  }

  Future<void> _deleteOne(MailItem mail) => _delete([mail]);

  Future<void> _delete(List<MailItem> mails) async {
    if (_acting || mails.isEmpty) return;
    final s = AppStrings.of(context);
    final unclaimed = mails.where((m) => m.isClaimable(_now)).length;
    if (unclaimed > 0 || mails.length > 1) {
      final ok = await confirmAction(
        context,
        title: mails.length > 1
            ? s.get('log_delete_many_title')
            : s.mailDeleteUnclaimedTitle,
        message: mails.length == 1
            ? s.mailDeleteUnclaimedBody
            : unclaimed > 0
                ? s.fill('log_delete_unclaimed_many', unclaimed)
                : s.fill('log_delete_many_body', mails.length),
        confirmLabel: s.mailDelete,
      );
      if (!ok || !mounted) return;
    }
    final showProgress = mails.length > 1;
    setState(() {
      _acting = true;
      _bulkProgress = showProgress
          ? (key: 'log_deleting_progress', done: 0, total: mails.length)
          : null;
    });
    final cubit = context.read<CityCubit>();
    try {
      for (var i = 0; i < mails.length; i++) {
        if (!mounted) return;
        // The first refusal is shown and stops the rest.
        if (await cubit.deleteMail(mails[i].id) == null) break;
        if (showProgress && mounted) {
          setState(() => _bulkProgress = (
                key: 'log_deleting_progress',
                done: i + 1,
                total: mails.length,
              ));
        }
      }
      if (mounted) await _reload();
    } finally {
      if (mounted) {
        setState(() {
          _acting = false;
          _bulkProgress = null;
        });
      }
    }
  }

  List<MailItem> get _ticked =>
      _filtered.where((m) => _selected.contains(m.id)).toList();

  void _toggle(MailItem mail) => setState(() {
        if (!_selected.remove(mail.id)) _selected.add(mail.id);
      });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final unread = _mailbox?.unread ?? const MailUnreadCounts();
    final unclaimed = _mailbox?.unclaimedCount ?? 0;
    final items = _filtered;
    final guidedMail = _guidedMail;
    final now = _now;
    final ticked = _ticked.length;
    final unstar = ticked == 1 && _ticked.first.starredAt != null;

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
        title: _tab == MailCategory.system ? s.mailTitle : s.get('log_title'),
        tabs: Kit2Tabs<MailCategory>(
          current: _tab,
          onChanged: _selectTab,
          items: [
            for (final (tab, label) in [
              (MailCategory.battle, s.mailTabBattle),
              (MailCategory.scout, s.mailTabScout),
              (MailCategory.system, s.mailTabSystem),
              (MailCategory.starred, s.mailTabStarred),
            ])
              (value: tab, label: label, count: unread.forCategory(tab)),
          ],
        ),
        bottom: Kit2ActionBar(actions: [
          (
            icon: ticked > 0 ? Icons.check_box : Icons.check_box_outlined,
            label: s.get(ticked > 0 && ticked == items.length
                ? 'log_unselect'
                : 'log_select_all'),
            onTap: _acting || items.isEmpty
                ? null
                : () => setState(() {
                      if (ticked == items.length) {
                        _selected.clear();
                      } else {
                        _selected.addAll(items.map((m) => m.id));
                      }
                    }),
          ),
          (
            icon: Icons.mark_email_read_outlined,
            label: s.get('log_mark_read'),
            onTap: _acting || (ticked == 0 && unread.forCategory(_tab) == 0)
                ? null
                : _markRead,
          ),
          (
            icon: Icons.shield_outlined,
            label: s.revengeTitle,
            onTap: _acting ? null : _openRevenge,
          ),
          (
            icon: unstar ? Icons.star : Icons.star_border,
            label: unstar ? s.mailUnstar : s.mailStar,
            onTap: _acting || ticked != 1 ? null : () => _starOne(_ticked.first.id),
          ),
          (
            icon: Icons.ios_share,
            label: s.mailShare,
            onTap: _acting || ticked != 1 ? null : () => _shareOne(_ticked.first.id),
          ),
          (
            icon: Icons.delete_outline,
            label: s.mailDelete,
            onTap: _acting || ticked == 0 ? null : () => _delete(_ticked),
          ),
        ]),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Night 3 / stage 2: one card per section, so the player sees where the mail is.
            if ((_mailbox?.sections ?? const []).isNotEmpty)
              SizedBox(
                height: 74,
                child: ListView.separated(
                  key: const ValueKey('mail_sections'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  itemCount: _mailbox!.sections.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final section = _mailbox!.sections[i];
                    final tab = MailCategory.fromKey(section.category);
                    return _SectionCard(
                      key: ValueKey('mail_section_${section.category}'),
                      label: switch (tab) {
                        MailCategory.battle => s.mailTabBattle,
                        MailCategory.scout => s.mailTabScout,
                        MailCategory.system => s.mailTabSystem,
                        MailCategory.starred => s.mailTabStarred,
                      },
                      unread: section.unread,
                      lastLine: section.lastLine,
                      lastAt: section.lastAt,
                      selected: _tab == tab,
                      onTap: _acting
                          ? null
                          : () => _selectTab(tab),
                    );
                  },
                ),
              ),
            if (_bulkProgress case final p?)
              Padding(
                key: const ValueKey('mail_bulk_progress'),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF14223A),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0x99D9A441)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        s.fillAll(p.key, {
                          'done': '${p.done}',
                          'total': '${p.total}',
                        }),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Kit2Colors.title,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Kit2Bar(
                        height: 8,
                        parts: [
                          (
                            p.total == 0 ? 0.0 : p.done / p.total,
                            Kit2Colors.line,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            if (unclaimed > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: GameButton(
                  label: '${s.mailClaimAll} ($unclaimed)',
                  icon: Icons.card_giftcard,
                  variant: GameButtonVariant.green,
                  height: 44,
                  busy: _acting,
                  onTap: _acting ? null : _claimAll,
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppTheme.gold),
                    )
                  : _error != null
                      ? Kit2LoadError(
                          message:
                              s.error(_error!.code, network: _error!.isNetwork),
                          onRetry: _reload,
                        )
                      : items.isEmpty
                          ? Kit2Empty(s.mailEmpty)
                          : ListView.separated(
                              padding:
                                  const EdgeInsets.fromLTRB(12, 10, 12, 14),
                              itemCount: items.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, i) => GuideSpotlight(
                                active: items[i].id == guidedMail?.id,
                                circular: false,
                                arrowOnTop: false,
                                child: _card(s, items[i], now),
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(AppStrings s, MailItem mail, DateTime now) {
    final checked = _selected.isEmpty ? null : _selected.contains(mail.id);
    void onTap() {
      if (_acting) return;
      checked == null ? _openMail(mail) : _toggle(mail);
    }

    void onLongPress() {
      if (_acting) return;
      _toggle(mail);
    }

    final badge =
        mail.createdAt == null ? null : s.dayMark(mail.createdAt!, now);

    switch (mail.category) {
      // A favourite keeps its own category, so this case is only here to keep the switch total.
      case MailCategory.starred:
      case MailCategory.battle:
        final view = BattleReportView(mail.data);
        final color = view.won
            ? Kit2Colors.mine
            : view.draw
                ? Kit2Colors.line
                : Kit2Colors.theirs;
        return PictureCard(
          picture: GameArt.reportBannerFor(
            outcome: view.outcome,
            isRally: mail.data['rally_id'] != null,
            isDefender: view.isDefender,
          ),
          title: mail.outcomeWord(s),
          titleColor: color,
          accent: color,
          lines: [mail.battleHeadline(s), mail.battleResultLine(s)],
          badge: badge,
          unread: !mail.isRead,
          checked: checked,
          onTap: onTap,
          onLongPress: onLongPress,
        );
      case MailCategory.scout:
        final d = mail.data;
        return PictureCard(
          picture: GameArt.reportBanner('scout'),
          title: s.get('scout_word'),
          titleColor: Kit2Colors.info,
          accent: Kit2Colors.info,
          lines: [
            [
              (d['city_name'] as String?) ?? mail.title,
              if (coordsText(d) case final String at) at,
            ].join(' · '),
            '${s.power}: ${s.compactAmount((d['power'] as num?) ?? 0)}',
          ],
          badge: badge,
          unread: !mail.isRead,
          checked: checked,
          onTap: onTap,
          onLongPress: onLongPress,
        );
      case MailCategory.system:
        return GestureDetector(
          onLongPress: onLongPress,
          child: Kit2ListRow(
            picture: GameArt.menu(mail.isClaimable(now) ? 'gifts' : 'mail'),
            title: mail.letterTitle(s),
            subtitle: [
              mail.letterBody(s),
              if (mail.hasAttachments)
                mail.isClaimed ? s.mailClaimed : s.mailAttachmentsTag,
              mail.expiryText(s, now),
            ].where((line) => line.isNotEmpty).join('\n'),
            onTap: onTap,
            action: checked != null
                ? Icon(
                    checked ? Icons.check_box : Icons.check_box_outline_blank,
                    color: Kit2Colors.title)
                : mail.isRead
                    ? null
                    : const CircleAvatar(
                        radius: 5, backgroundColor: Color(0xFFE05246)),
          ),
        );
    }
  }
}

/// A letter of the game, with its gifts when it has any.
class _LetterDialog extends StatelessWidget {
  const _LetterDialog({
    required this.mail,
    required this.onDelete,
    this.onClaim,
  });

  final MailItem mail;
  final VoidCallback onDelete;
  final VoidCallback? onClaim;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final body = mail.letterBody(s);
    return GameDialog(
      title: mail.letterTitle(s),
      actions: [
        if (onClaim != null)
          GameButton(
            label: s.mailClaim,
            icon: Icons.card_giftcard,
            variant: GameButtonVariant.green,
            onTap: onClaim,
          ),
        Row(
          children: [
            Expanded(
              child: GameButton(
                label: s.mailDelete,
                variant: GameButtonVariant.red,
                height: 44,
                onTap: onDelete,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GameButton(
                label: s.ok,
                height: 44,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (body.isNotEmpty) ...[
            Text(body,
                style: const TextStyle(color: AppTheme.ivory, height: 1.45)),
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
      ),
    );
  }
}

/// One section card on the mail home (night 3, stage 2).
class _SectionCard extends StatelessWidget {
  const _SectionCard({
    super.key,
    required this.label,
    required this.unread,
    required this.lastLine,
    required this.lastAt,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int unread;
  final String? lastLine;
  final DateTime? lastAt;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 132,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1B2A3C) : const Color(0xFF121E2E),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? Kit2Colors.title : const Color(0x336B7C93),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Kit2Colors.title,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (unread > 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE05246),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$unread',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
              ],
            ),
            Text(
              lastLine ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFB9C4D2), fontSize: 11),
            ),
            Text(
              lastAt == null ? '' : s.dayMark(lastAt!, DateTime.now().toUtc()),
              style: const TextStyle(color: Color(0xFF8A97A8), fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}
