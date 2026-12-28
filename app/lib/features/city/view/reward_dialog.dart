import 'package:flutter/material.dart';

import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../data/reward.dart';
import 'quality_color.dart';
import 'slot_sheet.dart';

/// The one "congratulations" window every claim ends with.
Future<void> showRewardDialog(BuildContext context, Reward reward) =>
    _show(context, reward, received: true);

/// What a chest holds, before it can be claimed.
Future<void> showRewardPreview(BuildContext context, Reward reward) =>
    _show(context, reward, received: false);

Future<void> _show(
  BuildContext context,
  Reward reward, {
  required bool received,
}) {
  final s = AppStrings.of(context);
  if (received) {
    final hasCoins = reward.lines.any((l) => l.kind == RewardKind.gold);
    GameAudio.instance.playSfx(
      hasCoins ? GameSfx.claimCoins : GameSfx.claimResource,
    );
    showRewardFlyBurst(
      context,
      icons: [
        for (final line in reward.lines.take(5))
          switch (line.kind) {
            RewardKind.gold => Icons.monetization_on,
            RewardKind.resource => Icons.inventory_2,
            RewardKind.gem || RewardKind.anyGem => Icons.diamond,
            _ => Icons.auto_awesome,
          },
      ],
    );
  } else {
    GameAudio.instance.playSfx(GameSfx.dialogOpen);
  }
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Stack(
      alignment: Alignment.center,
      children: [
        if (received) const Positioned.fill(child: GoldSparksBurst()),
        GameDialog(
          title: received ? s.congrats : s.chestContents,
          actions: [
            GameButton(
              label: s.ok,
              variant:
                  received ? GameButtonVariant.green : GameButtonVariant.gold,
              onTap: () {
                GameAudio.instance.playSfx(GameSfx.dialogClose);
                Navigator.of(dialogContext).pop();
              },
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (received) ...[
                Text(
                  s.youReceived,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.sand),
                ),
                const SizedBox(height: 10),
              ],
              RewardLines(reward: reward),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Every line of a reward with its picture and amount.
class RewardLines extends StatelessWidget {
  const RewardLines({super.key, required this.reward});

  final Reward reward;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in reward.lines) _RewardRow(line: line),
        ],
      );
}

class _RewardRow extends StatelessWidget {
  const _RewardRow({required this.line});

  final RewardLine line;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final color = switch (line.kind) {
      RewardKind.material => qualityColor(line.tier),
      RewardKind.gem => gradeColor(int.tryParse(line.tier) ?? 1),
      _ => AppTheme.ivory,
    };
    final name = switch (line.kind) {
      RewardKind.resource => s.resource(line.key),
      RewardKind.gold => s.gold,
      RewardKind.material =>
        '${s.materialName(line.key)} · ${s.qualityName(line.tier)}',
      RewardKind.gem =>
        '${s.gemName(line.key)} · ${s.gemGrade(int.tryParse(line.tier) ?? 1)}',
      RewardKind.anyMaterial => s.randomMaterials,
      RewardKind.anyGem => s.randomGems,
      RewardKind.universalShards => s.universalShards,
      RewardKind.summonSeals => s.summonSealsName,
      RewardKind.vipPoints => s.vipPointsName,
      RewardKind.item => s.itemName(line.key),
      RewardKind.title => s.newTitle(line.key),
    };

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 12,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: const Color(0x4D0A131E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x33D9A441)),
      ),
      child: Row(
        children: [
          SizedBox(width: 34, height: 34, child: Center(child: _icon(color))),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ),
          if (line.kind != RewardKind.title) ...[
            const SizedBox(width: 10),
            Text(
              '×${formatAmount(line.amount)}',
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                color: Color(0xFFF3CF7A),
                fontWeight: FontWeight.w900,
                fontSize: 15,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _icon(Color color) {
    Widget image(String path, IconData fallback) => GameAssetImage(
          assetPath: path,
          width: 32,
          height: 32,
          fallback: Icon(fallback, size: 24, color: color),
        );

    return switch (line.kind) {
      RewardKind.resource => ResourceIcon(line.key, size: 24),
      RewardKind.gold => const CurrencyIcon.gold(size: 28),
      RewardKind.material =>
        image(GameAssetImage.material(line.key), Icons.category),
      RewardKind.gem => image(GameAssetImage.gem(line.key), Icons.diamond),
      RewardKind.anyMaterial =>
        const Icon(Icons.category, size: 24, color: AppTheme.gold),
      RewardKind.anyGem =>
        const Icon(Icons.diamond, size: 24, color: AppTheme.gold),
      RewardKind.universalShards =>
        const Icon(Icons.auto_awesome, size: 24, color: AppTheme.gold),
      RewardKind.summonSeals =>
        image(GameAssetImage.summonSeal, Icons.confirmation_number),
      RewardKind.vipPoints =>
        const Icon(Icons.star, size: 24, color: AppTheme.gold),
      RewardKind.item => ItemArtIcon(
          itemKey: line.key,
          size: 32,
          fallbackIcon: Icons.shield,
        ),
      RewardKind.title =>
        const Icon(Icons.workspace_premium, size: 26, color: AppTheme.gold),
    };
  }
}
