import 'package:flutter/material.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../data/mail.dart';
import '../data/reward.dart';
import 'mail_text.dart';
import 'reward_dialog.dart';

/// What the scouts saw in another city.
class ScoutReportScreen extends StatelessWidget {
  const ScoutReportScreen({
    super.key,
    required this.mail,
    required this.now,
    required this.onDelete,
    this.onShowOnMap,
  });

  final MailItem mail;
  final DateTime now;
  final VoidCallback onDelete;
  final VoidCallback? onShowOnMap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final d = mail.data;
    final resources = Reward.fromJson({'resources': d['resources']});
    final troops = (d['troops_detail'] as List?)?.whereType<Map>().toList();
    final total = (d['total_troops'] as num?) ?? 0;
    final allies = (d['reinforcement_troops'] as num?) ?? 0;
    final where = [
      (d['city_name'] as String?) ?? mail.title,
      '${s.building('palace')} ${d['palace_level'] ?? 1}',
      if (coordsText(d) case final String at) at,
    ].join(' · ');

    return Kit2Screen(
      title: s.get('scout_report_title'),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: GameButton(
                label: s.mailDelete,
                variant: GameButtonVariant.red,
                onTap: onDelete,
              ),
            ),
            if (onShowOnMap != null) ...[
              const SizedBox(width: 10),
              Expanded(
                child: GameButton(
                  label: s.mailViewOnMap,
                  variant: GameButtonVariant.green,
                  onTap: onShowOnMap,
                ),
              ),
            ],
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Kit2Banner(
            height: 124,
            picture: GameArt.reportBanner('scout'),
            children: [
              PositionedDirectional(
                top: 10,
                start: 14,
                end: 100,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.get('scout_success'),
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        shadows: [Shadow(color: Colors.black, blurRadius: 5)],
                      ),
                    ),
                    Text(
                      where,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                      ),
                    ),
                  ],
                ),
              ),
              if (mail.createdAt != null)
                PositionedDirectional(
                  bottom: 8,
                  end: 10,
                  child: Kit2Badge(s.ago(now.difference(mail.createdAt!)),
                      color: Kit2Colors.mine),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (resources.isNotEmpty) ...[
                  Kit2Section(s.mailScoutResources),
                  RewardLines(reward: resources, columns: 5, centered: false),
                ],
                Kit2Section(
                    '${s.get('scout_army')} · ${s.compactAmount(total)}'),
                if (troops == null)
                  _note(s.mailScoutWatchtowerHint)
                else if (troops.isEmpty)
                  _note(s.noTroopsYet)
                else
                  TileGrid(
                    children: [
                      for (final t in troops)
                        _troopTile(s, (t['type'] as String?) ?? 'infantry',
                            (t['tier'] as num?)?.toInt() ?? 1, t['count']),
                    ],
                  ),
                Kit2Section(s.get('report_defense')),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Kit2Chip(
                        '${s.power}: ${s.compactAmount((d['power'] as num?) ?? 0)}'),
                    if (allies > 0)
                      Kit2Chip(
                        '${s.scoutReinforcementTroops}: ${s.compactAmount(allies)}',
                        good: false,
                      ),
                    // A shielded city turns scouts away, so there was none.
                    Kit2Chip(s.get('scout_no_shield'), good: true),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  mail.expiryText(s),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.sand, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _troopTile(AppStrings s, String type, int tier, Object? count) =>
      ItemTile(
        picture: GameArt.troopTier(type, tier),
        name: s.troop(type),
        rarity: GameArt.gradeRarity(tier),
        top: '${s.tier} $tier',
        bottom: s.compactAmount((count as num?) ?? 0),
        fallbackIcon: Icons.shield,
      );

  Widget _note(String text) => Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppTheme.sand, fontSize: 13),
      );
}
