import 'package:flutter/material.dart';

import '../../../core/art/game_art.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../data/reward.dart';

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
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0xE6060A12),
    transitionDuration: GameAudio.instance.reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 220),
    transitionBuilder: (_, animation, __, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (_, __, ___) =>
        _RewardWindow(reward: reward, received: received),
  );
}

/// Night garden, a green ribbon, and everything in tiles.
class _RewardWindow extends StatelessWidget {
  const _RewardWindow({required this.reward, required this.received});

  final Reward reward;
  final bool received;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final screen = MediaQuery.sizeOf(context);
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          GameAssetImage(
            assetPath: GameArt.buildingInterior('wish_house')!,
            fit: BoxFit.cover,
            decodeWidth: screen.width,
            fallback: const SizedBox.shrink(),
          ),
          const ColoredBox(color: Color(0x99080C14)),
          if (received) const GoldSparksBurst(),
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Stack(
                          alignment: Alignment.topCenter,
                          children: [
                            if (received)
                              Positioned.fill(
                                child: OverflowBox(
                                  maxWidth: 460,
                                  maxHeight: 460,
                                  child: Opacity(
                                    opacity: .5,
                                    child: GameAssetImage(
                                      assetPath: GameArt.kit2('victory_glow'),
                                      decodeWidth: 460,
                                      fallback: const SizedBox.shrink(),
                                    ),
                                  ),
                                ),
                              ),
                            _content(context, s),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  child: SizedBox(
                    width: 200,
                    child: GameButton(
                      label: s.ok,
                      variant: received
                          ? GameButtonVariant.green
                          : GameButtonVariant.gold,
                      height: 50,
                      onTap: () {
                        GameAudio.instance.playSfx(GameSfx.dialogClose);
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, AppStrings s) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameTitleRibbon(
              title: received ? s.congrats : s.chestContents, height: 92),
          if (received)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                s.youReceived,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: RewardLines(reward: reward),
          ),
        ],
      );
}

/// Everything in a reward as tiles. Tapping one says its name under them.
class RewardLines extends StatefulWidget {
  const RewardLines({
    super.key,
    required this.reward,
    this.columns = 3,
    this.centered = true,
  });

  final Reward reward;
  final int columns;
  final bool centered;

  @override
  State<RewardLines> createState() => _RewardLinesState();
}

class _RewardLinesState extends State<RewardLines> {
  RewardLine? _open;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final lines = widget.reward.lines;
    final named = [
      // A title has no amount to tell it by.
      ...lines.where((l) => l.kind == RewardKind.title),
      if (_open case final RewardLine open
          when open.kind != RewardKind.title && lines.contains(open))
        open,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TileGrid(
          columns: widget.columns,
          centered: widget.centered,
          children: [
            for (final line in lines)
              _tile(
                s,
                line,
                selected: line == _open,
                onTap: () =>
                    setState(() => _open = line == _open ? null : line),
              ),
          ],
        ),
        for (final line in named)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _name(s, line),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Kit2Colors.title,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
      ],
    );
  }

  static String _name(AppStrings s, RewardLine line) => switch (line.kind) {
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

  static Widget _tile(
    AppStrings s,
    RewardLine line, {
    required bool selected,
    required VoidCallback onTap,
  }) {
    final (picture, rarity, icon) = switch (line.kind) {
      RewardKind.resource => (
          GameArt.resource(line.key),
          GameArt.resourceRarity(line.key),
          Icons.inventory_2_outlined
        ),
      RewardKind.gold => (
          GameArt.itemPicture('gold'),
          GameRarity.legendary,
          Icons.monetization_on
        ),
      RewardKind.material => (
          GameArt.material(line.key),
          GameArt.qualityRarity(line.tier),
          Icons.category
        ),
      RewardKind.gem => (
          GameArt.gem(line.key),
          GameArt.gradeRarity(int.tryParse(line.tier) ?? 1),
          Icons.diamond
        ),
      RewardKind.anyMaterial => (
          GameArt.material('map_scroll'),
          GameRarity.uncommon,
          Icons.category
        ),
      RewardKind.anyGem => (
          GameArt.itemPicture('crystal'),
          GameRarity.rare,
          Icons.diamond
        ),
      RewardKind.universalShards => (
          GameArt.itemPicture('hero_shard'),
          GameRarity.legendary,
          Icons.auto_awesome
        ),
      RewardKind.summonSeals => (
          GameArt.itemPicture('summon_scroll'),
          GameRarity.epic,
          Icons.confirmation_number
        ),
      RewardKind.vipPoints => (
          GameArt.shop('crown'),
          GameRarity.legendary,
          Icons.star
        ),
      RewardKind.item => (
          GameArt.item(line.key) ?? '',
          GameArt.itemRarity(line.key),
          Icons.shield
        ),
      RewardKind.title => (
          GameArt.title(line.key),
          GameRarity.legendary,
          Icons.workspace_premium
        ),
    };
    final badge =
        line.kind == RewardKind.item ? GameArt.itemBadge(line.key) : null;
    final amount =
        line.kind == RewardKind.title ? null : s.compactAmount(line.amount);
    // Resources carry their amount above, counted things below.
    final isResource = line.kind == RewardKind.resource;
    return ItemTile(
      picture: picture,
      name: _name(s, line),
      rarity: rarity,
      top: isResource ? amount : (badge == null ? null : s.itemBadge(badge)),
      bottom: isResource ? null : amount,
      selected: selected,
      onTap: onTap,
      fallbackIcon: icon,
    );
  }
}
