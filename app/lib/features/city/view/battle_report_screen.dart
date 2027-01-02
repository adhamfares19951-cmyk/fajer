import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/emir_portrait.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../data/battle_report_view.dart';
import '../data/mail.dart';
import '../data/reward.dart';
import 'battle_screen.dart';
import 'mail_text.dart';
import 'reward_dialog.dart';

enum _ReportTab { summary, armies, rounds }

/// One battle in full: the result, both armies and the rounds. The player is always on
/// the starting side of the screen, in green.
class BattleReportScreen extends StatefulWidget {
  const BattleReportScreen({
    super.key,
    required this.mail,
    required this.now,
    required this.onDelete,
    this.onShowOnMap,
    this.onClaim,
  });

  final MailItem mail;

  /// Time of the server, for "today" and "yesterday".
  final DateTime now;
  final VoidCallback onDelete;
  final VoidCallback? onShowOnMap;
  final VoidCallback? onClaim;

  @override
  State<BattleReportScreen> createState() => _BattleReportScreenState();
}

class _BattleReportScreenState extends State<BattleReportScreen> {
  _ReportTab _tab = _ReportTab.summary;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final report = _Report(widget.mail, s);
    return Kit2Screen(
      title: s.get('report_title'),
      tabs: Kit2Tabs<_ReportTab>(
        current: _tab,
        onChanged: (t) => setState(() => _tab = t),
        items: [
          for (final t in _ReportTab.values)
            (value: t, label: s.get('report_tab_${t.name}'), count: 0),
        ],
      ),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.onClaim != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: GameButton(
                label: s.mailClaim,
                variant: GameButtonVariant.green,
                onTap: widget.onClaim,
              ),
            ),
          Kit2ActionBar(actions: [
            if (widget.onShowOnMap != null)
              (
                icon: Icons.public,
                label: s.mailViewOnMap,
                onTap: widget.onShowOnMap,
              ),
            (
              icon: Icons.delete_outline,
              label: s.mailDelete,
              onTap: widget.onDelete,
            ),
          ]),
        ],
      ),
      body: switch (_tab) {
        _ReportTab.summary => _Summary(report: report, now: widget.now),
        _ReportTab.armies => _Armies(report: report),
        _ReportTab.rounds => _Rounds(report: report),
      },
    );
  }
}

/// One side of the battle, as the server saved it.
class _Side {
  _Side({
    required this.name,
    required this.army,
    required this.heroKey,
    required this.coords,
    this.enemyKey,
    this.isMe = false,
  });

  final String name;
  final Map army;
  final String? heroKey;
  final String? coords;

  /// Camp or enemy of the map, when it is not a player.
  final String? enemyKey;
  final bool isMe;

  int? total(String key) => (army[key] as num?)?.toInt();

  int? get lostPower {
    final from = army['initial_power'], to = army['remaining_power'];
    return from is num && to is num ? (from - to).round() : null;
  }

  List<Map> get stacks =>
      ((army['stacks'] as List?) ?? const []).whereType<Map>().toList();
}

class _Report {
  _Report(this.mail, AppStrings s) : view = BattleReportView(mail.data) {
    final d = mail.data;
    final pve = d['mode'] == 'pve';
    _Side side(String key, {required bool isMe}) {
      final saved = d['${key}_name'] as String?;
      final hero = d['${key}_hero_key'] as String?;
      return _Side(
        name: isMe
            ? saved ?? s.myCity
            : pve
                ? mail.opponentName(s)
                : saved ?? mail.opponentName(s),
        army: (d[key] as Map?) ?? const {},
        heroKey: hero == null || hero.isEmpty ? null : hero,
        coords: coordsText(d['${key}_coords']),
        enemyKey: pve && !isMe ? view.targetLabel : null,
        isMe: isMe,
      );
    }

    mine = side(view.isDefender ? 'defender' : 'attacker', isMe: true);
    theirs = side(view.isDefender ? 'attacker' : 'defender', isMe: false);
  }

  final MailItem mail;
  final BattleReportView view;
  late final _Side mine;
  late final _Side theirs;

  /// In a rally the report's own loot is everyone's; the player gets a share of it.
  Map? get share => mail.data['rally_participant'] as Map?;

  bool get hasSiege => (view.isDefender ? theirs : mine)
      .stacks
      .any((e) => e['type'] == 'siege' && (e['initial'] as num? ?? 0) > 0);
}

class _Summary extends StatelessWidget {
  const _Summary({required this.report, required this.now});

  final _Report report;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final d = report.mail.data;
    final view = report.view;
    final mySide = view.isDefender ? 'defender' : 'attacker';
    final reasons = ((d['reasons'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final share = report.share;
    final prize = share == null
        ? Reward.fromJson({
            'resources': view.loot,
            'materials': d['materials_loot'],
            'gems': d['gems_loot'],
          })
        : Reward.fromJson({
            'resources': BattleReportView.lootOf(share['loot']),
            'materials': share['materials'],
            'gems': share['gems'],
          });
    final xp =
        share == null ? view.xpGained : (share['xp'] as num?)?.toInt() ?? 0;
    final teamLoot = share == null ? const <String, int>{} : view.loot;

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _banner(context, s),
        _VersusStrip(report: report),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CompareTable(mine: report.mine, theirs: report.theirs),
              if (prize.isNotEmpty || xp > 0) ...[
                Kit2Section(
                  share != null
                      ? s.rallyYourShare
                      : view.isDefender
                          ? s.lootLost
                          : s.get('report_loot'),
                  key: share != null ? const ValueKey('mail_rally_share') : null,
                ),
                if (prize.isNotEmpty)
                  RewardLines(reward: prize, columns: 5, centered: false),
                if (xp > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Kit2Chip(AppStrings.ltr('+${s.exactAmount(xp)} XP'),
                          good: true),
                    ),
                  ),
              ],
              if (share?['reward_capped'] == true)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    s.rallyRewardCapped,
                    key: const ValueKey('mail_rally_reward_capped'),
                    style: const TextStyle(
                      color: Color(0xFFFFB085),
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              if (teamLoot.isNotEmpty) ...[
                Kit2Section(s.rallyTotalLoot),
                RewardLines(
                  key: const ValueKey('mail_rally_total_loot'),
                  reward: Reward.fromJson({'resources': teamLoot}),
                  columns: 5,
                  centered: false,
                ),
              ],
              if (reasons.isNotEmpty) ...[
                Kit2Section(view.draw
                    ? s.mailBattleReasons
                    : s.get(view.won ? 'report_why_won' : 'report_why_lost')),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in reasons)
                      Kit2Chip(
                        s.battleReasonText(r, mySide),
                        arrow: true,
                        good: r['code'] == 'even_match'
                            ? null
                            : r['favored'] == mySide,
                      ),
                  ],
                ),
              ],
              if (d['defense_line'] case final Map line) ...[
                Kit2Section(s.get('report_defense')),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  Kit2Chip(
                    '${s.defenseLineFighting}: '
                    '${s.compactAmount((line['fighting_total'] as num?) ?? 0)}',
                    key: const ValueKey('mail_defense_line_fighting'),
                  ),
                  Kit2Chip(
                    '${s.defenseLineReserve}: '
                    '${s.compactAmount((line['reserve_total'] as num?) ?? 0)}',
                    key: const ValueKey('mail_defense_line_reserve'),
                  ),
                ]),
              ],
              if (share != null)
                ..._ownPart(s, s.rallyParticipantReportTitle, share),
              if (d['ally_reinforcement'] case final Map ally)
                ..._ownPart(
                  s,
                  '${s.reinforceAllyBattleLosses} '
                  '${ally['reinforced_city_name'] ?? ''}'
                      .trim(),
                  ally,
                ),
              const SizedBox(height: 12),
              Text(
                report.mail.expiryText(s, now),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The player's own soldiers inside a larger army.
  List<Widget> _ownPart(AppStrings s, String title, Map part) => [
        Kit2Section(title),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (key, label, good) in [
            ('initial_total', s.mailInitial, null),
            ('remaining_total', s.mailRemaining, true),
            ('wounded_total', s.woundedLabel, null),
            ('dead_total', s.deadLabel, false),
          ])
            if (part[key] is num)
              Kit2Chip('$label: ${s.compactAmount(part[key] as num)}',
                  good: good),
        ]),
      ];

  Widget _banner(BuildContext context, AppStrings s) {
    final mail = report.mail;
    final view = report.view;
    final hero = report.mine.heroKey;
    return Kit2Banner(
      height: 150,
      picture: GameArt.reportBannerFor(
        outcome: view.outcome,
        isRally: mail.data['rally_id'] != null,
        isDefender: view.isDefender,
        hasSiege: report.hasSiege,
      ),
      children: [
        PositionedDirectional(
          start: 0,
          top: 4,
          bottom: 0,
          width: 144,
          child: GameAssetImage(
            assetPath: hero == null ? GameArt.emir : GameArt.hero(hero),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            decodeWidth: 144,
            fallback: const SizedBox.shrink(),
          ),
        ),
        PositionedDirectional(
          start: 138,
          end: 12,
          top: 8,
          bottom: 10,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(child: _OutcomeWord(mail.outcomeWord(s), view: view)),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: view.won
                      ? const Color(0xE61C5A30)
                      : view.draw
                          ? const Color(0xE65A4A1C)
                          : const Color(0xE66B2426),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: _outcomeColor(view)),
                ),
                child: Text(
                  mail.battleHeadline(s),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (mail.createdAt != null) ...[
                const SizedBox(height: 4),
                Text(
                  s.dayAndTime(mail.createdAt!, now),
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

Color _outcomeColor(BattleReportView view) => view.won
    ? Kit2Colors.mine
    : view.draw
        ? Kit2Colors.line
        : Kit2Colors.theirs;

class _OutcomeWord extends StatelessWidget {
  const _OutcomeWord(this.word, {required this.view});

  final String word;
  final BattleReportView view;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Stack(
          children: [
            Text(
              word,
              style: _style.copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 4
                  ..color = const Color(0xCC2A1606),
              ),
            ),
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (box) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: view.won || view.draw
                    ? const [Color(0xFFFFF6CF), Color(0xFFF2B93B)]
                    : const [Color(0xFFFFD9D2), Color(0xFFE0584E)],
              ).createShader(box),
              child: ExcludeSemantics(child: Text(word, style: _style)),
            ),
          ],
        ),
      );

  static const _style =
      TextStyle(fontSize: 38, height: 1.2, fontWeight: FontWeight.w900);
}

/// Hero, camp or city of one side.
class _Portrait extends StatelessWidget {
  const _Portrait(this.side, {required this.size, this.round = false});

  final _Side side;
  final double size;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final color = side.isMe ? Kit2Colors.mine : Kit2Colors.theirs;
    final shape =
        round ? BorderRadius.circular(size / 2) : BorderRadius.circular(9);
    final hero = side.heroKey;
    return Container(
      width: size,
      height: size,
      foregroundDecoration: BoxDecoration(
        borderRadius: shape,
        border: Border.all(color: round ? Kit2Colors.line : color, width: 2),
      ),
      decoration:
          BoxDecoration(borderRadius: shape, color: const Color(0xFF14202F)),
      child: ClipRRect(
        borderRadius: shape,
        child: hero != null
            // The face: the pictures show heroes from head to waist.
            ? Transform.scale(
                scale: 1.45,
                alignment: const Alignment(0, -.92),
                child: GameAssetImage(
                  assetPath: GameArt.hero(hero),
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  decodeWidth: size * 1.45,
                  fallback: Icon(Icons.person, size: size * .6, color: color),
                ),
              )
            : side.isMe
                ? const EmirPortrait.face()
                : Padding(
                    padding: const EdgeInsets.all(3),
                    child: GameAssetImage(
                      assetPath: side.enemyKey != null
                          ? GameArt.mapEnemy(side.enemyKey!)
                          : GameArt.castle,
                      decodeWidth: size,
                      fallback:
                          Icon(Icons.fort, size: size * .6, color: color),
                    ),
                  ),
      ),
    );
  }
}

class _VersusStrip extends StatelessWidget {
  const _VersusStrip({required this.report});

  final _Report report;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.centerStart,
          end: AlignmentDirectional.centerEnd,
          colors: [Color(0xFF1F4B2E), Color(0xFF101B2B), Color(0xFF58222B)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          children: [
            Expanded(child: _side(report.mine)),
            SizedBox.square(
              dimension: 52,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  GameAssetImage(
                    assetPath: GameArt.kit2('vs_badge'),
                    decodeWidth: 52,
                    fallback: const CircleAvatar(
                        radius: 20, backgroundColor: Color(0xFF26364F)),
                  ),
                  SizedBox(
                    width: 25,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        s.get('report_vs'),
                        style: const TextStyle(
                          color: Kit2Colors.title,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          shadows: [Shadow(color: Colors.black, blurRadius: 3)],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _side(report.theirs)),
          ],
        ),
      ),
    );
  }

  Widget _side(_Side side) {
    final portrait = _Portrait(side, size: 46);
    final text = Expanded(
      child: Column(
        crossAxisAlignment:
            side.isMe ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            side.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: side.isMe ? TextAlign.start : TextAlign.end,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              height: 1.2,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (side.coords != null)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(side.coords!,
                  style: const TextStyle(color: AppTheme.sand, fontSize: 12)),
            ),
        ],
      ),
    );
    const gap = SizedBox(width: 7);
    return Row(
        // The last gap keeps the text off the badge between the two sides.
        children: side.isMe
            ? [portrait, gap, text, const SizedBox(width: 4)]
            : [const SizedBox(width: 4), text, gap, portrait]);
  }
}

/// My numbers against theirs, one line for each.
class _CompareTable extends StatelessWidget {
  const _CompareTable({required this.mine, required this.theirs});

  final _Side mine;
  final _Side theirs;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    // Whether more is better decides the colours; null for plain facts.
    final rows = <({String label, int? me, int? them, bool? more, bool minus})>[
      (
        label: s.get('report_lost_power'),
        me: mine.lostPower,
        them: theirs.lostPower,
        more: false,
        minus: true
      ),
      (
        label: s.get('report_army'),
        me: mine.total('initial_total'),
        them: theirs.total('initial_total'),
        more: null,
        minus: false
      ),
      (
        label: s.get('report_killed'),
        me: theirs.total('dead_total'),
        them: mine.total('dead_total'),
        more: true,
        minus: false
      ),
      (
        label: s.woundedLabel,
        me: mine.total('wounded_total'),
        them: theirs.total('wounded_total'),
        more: null,
        minus: false
      ),
      (
        label: s.deadLabel,
        me: mine.total('dead_total'),
        them: theirs.total('dead_total'),
        more: false,
        minus: false
      ),
      (
        label: s.get('report_survivors'),
        me: mine.total('remaining_total'),
        them: theirs.total('remaining_total'),
        more: true,
        minus: false
      ),
    ].where((r) => r.me != null || r.them != null).toList();

    return Column(
      children: [
        for (final (i, row) in rows.indexed)
          Container(
            constraints: const BoxConstraints(minHeight: 23),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1.5),
            color: i.isEven ? const Color(0xFF1A2638) : const Color(0xFF0E1826),
            child: Row(
              children: [
                Expanded(
                  child: _number(s, row.me, row.them, row,
                      AlignmentDirectional.centerStart),
                ),
                Text(
                  row.label,
                  style: const TextStyle(
                      color: AppTheme.sand, fontSize: 12.5, height: 1.15),
                ),
                Expanded(
                  child: _number(s, row.them, row.me, row,
                      AlignmentDirectional.centerEnd),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _number(
    AppStrings s,
    int? value,
    int? other,
    ({String label, int? me, int? them, bool? more, bool minus}) row,
    AlignmentGeometry side,
  ) {
    final better = row.more == null ||
            value == null ||
            other == null ||
            value == other
        ? null
        : (value > other) == row.more;
    final text = value == null
        ? '—'
        : AppStrings.ltr(
            '${row.minus && value > 0 ? '−' : ''}${s.compactAmount(value)}');
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: side,
      child: Text(
        text,
        style: TextStyle(
          color: switch (better) {
            true => Kit2Colors.mine,
            false => row.more! ? AppTheme.ivory : Kit2Colors.theirs,
            null => AppTheme.ivory,
          },
          fontSize: 13.5,
          height: 1.15,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _Armies extends StatelessWidget {
  const _Armies({required this.report});

  final _Report report;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final side in [report.mine, report.theirs])
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: side.isMe
                        ? const [Color(0xFF1F4B2E), Color(0xFF0F2318)]
                        : const [Color(0xFF52222B), Color(0xFF241219)],
                  ),
                ),
                child: _ArmyColumn(side: side),
              ),
            ),
        ],
      );
}

class _ArmyColumn extends StatelessWidget {
  const _ArmyColumn({required this.side});

  final _Side side;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final formation = side.army['formation'] as String?;
    return ListView(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 12),
      children: [
        Center(child: _Portrait(side, size: 56, round: true)),
        const SizedBox(height: 4),
        Text(
          side.name,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
        ),
        if (side.heroKey != null)
          Text(
            s.hero(side.heroKey!),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Kit2Colors.title, fontSize: 12),
          ),
        if (formation != null)
          Text(
            s.formationName(formation),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.sand, fontSize: 12),
          ),
        const SizedBox(height: 6),
        if (side.stacks.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              s.get('report_no_details'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.sand, fontSize: 12.5),
            ),
          )
        else
          for (final stack in side.stacks) _StackCard(stack: stack),
      ],
    );
  }
}

/// One kind of soldiers: how many are left, hurt and dead.
class _StackCard extends StatelessWidget {
  const _StackCard({required this.stack});

  final Map stack;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    int? n(String key) => (stack[key] as num?)?.toInt();
    final type = (stack['type'] as String?) ?? 'infantry';
    final tier = n('tier') ?? 1;
    final parts = [
      ('report_left', n('remaining'), Kit2Colors.mine),
      ('report_hurt', n('wounded'), Kit2Colors.wounded),
      ('report_dead', n('dead'), Kit2Colors.theirs),
    ];
    final total = math.max(
        1, n('initial') ?? parts.fold<int>(0, (sum, p) => sum + (p.$2 ?? 0)));

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
      decoration: BoxDecoration(
        color: const Color(0xB3060B12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x33FFFFFF)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 58,
            height: 92,
            child: Stack(
              children: [
                Positioned.fill(
                  child: GameAssetImage(
                    assetPath: GameArt.troopTier(type, tier),
                    decodeWidth: 92,
                    fallback: const Icon(Icons.shield,
                        size: 32, color: Kit2Colors.title),
                  ),
                ),
                PositionedDirectional(
                  top: 0,
                  start: 0,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 19),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0A93C),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '$tier',
                      style: const TextStyle(
                        color: Color(0xFF2A1606),
                        fontSize: 12.5,
                        height: 1.4,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.troop(type),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Kit2Bar(parts: [
                  for (final (_, count, color) in parts)
                    ((count ?? 0) / total, color),
                ]),
                const SizedBox(height: 3),
                for (final (label, count, color) in parts)
                  if (count != null)
                    Row(
                      children: [
                        Text(
                          s.get(label),
                          style: const TextStyle(
                              color: AppTheme.ivory, fontSize: 12, height: 1.5),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerEnd,
                            child: Text(
                              s.compactAmount(count),
                              style: TextStyle(
                                color: color,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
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

class _Rounds extends StatelessWidget {
  const _Rounds({required this.report});

  final _Report report;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final view = report.view;
    final rounds = view.rounds;
    if (rounds.isEmpty) return Kit2Empty(s.get('report_no_details'));

    Widget line(_Side side, double power, double start) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      side.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppTheme.sand, fontSize: 12),
                    ),
                  ),
                  Text(
                    s.compactAmount(power),
                    style: TextStyle(
                      color: side.isMe ? Kit2Colors.mine : Kit2Colors.theirs,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Kit2Bar(height: 9, parts: [
                (
                  start <= 0 ? 0 : (power / start).clamp(0.0, 1.0),
                  side.isMe ? Kit2Colors.mine : const Color(0xFFD9534F),
                ),
              ]),
            ],
          ),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
      children: [
        GameButton(
          label: s.mailReplayRounds,
          icon: Icons.play_arrow,
          variant: GameButtonVariant.gold,
          onTap: () => showBattlePlaybackDialog(context, report.mail.data),
        ),
        for (final (i, round) in rounds.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Kit2Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.roundLabel(i + 1),
                    style: const TextStyle(
                      color: Kit2Colors.title,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  line(report.mine, view.myPowerIn(round), view.myStartPower),
                  line(report.theirs, view.theirPowerIn(round),
                      view.theirStartPower),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
