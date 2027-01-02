import 'package:flutter/material.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';

/// What a medal shows when it is tapped: the medal, its name and bonus, and the one
/// action that belongs to it. Kept as its own widget so the panel can be rendered and
/// tested on its own, away from the sheet that hosts it.
class TitleSheetBody extends StatelessWidget {
  const TitleSheetBody({
    super.key,
    required this.titleKey,
    required this.unlocked,
    required this.equipped,
    required this.source,
    required this.onEquip,
    required this.onUnequip,
    required this.onClaim,
  });

  final String titleKey;
  final bool unlocked;
  final bool equipped;

  /// The achievement that hands this title out, from the same response, or null.
  final Map<String, dynamic>? source;

  final VoidCallback onEquip;
  final VoidCallback onUnequip;
  final VoidCallback onClaim;

  /// Drains the colour out of a medal the player has not earned yet.
  static const grey = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final medal = GameAssetImage(
      assetPath: GameArt.title(titleKey),
      width: 84,
      height: 84,
      decodeWidth: 160,
      fallback: Icon(
        unlocked ? Icons.workspace_premium : Icons.lock,
        color: unlocked ? Kit2Colors.title : Colors.white38,
      ),
    );

    return SizedBox(
      // Always the full width of the sheet, never as wide as the longest word in it.
      width: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
        Container(
          width: 92,
          height: 92,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF0A121C),
            border: Border.all(
              color: unlocked ? Kit2Colors.title : const Color(0xFF4F5E72),
              width: 2,
            ),
          ),
          child: Opacity(
            opacity: unlocked ? 1 : 0.55,
            child: unlocked
                ? medal
                : ColorFiltered(colorFilter: grey, child: medal),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          s.titleName(titleKey),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Kit2Colors.title,
            fontWeight: FontWeight.w900,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 10),
        if (unlocked)
          SizedBox(
            width: double.infinity,
            child: GameButton(
              label: equipped ? s.unequip : s.equip,
              variant:
                  equipped ? GameButtonVariant.red : GameButtonVariant.green,
              height: 42,
              onTap: equipped ? onUnequip : onEquip,
            ),
          )
        else if (source == null)
          Text(
            s.get('unlocked_by_achievements'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.sand, fontSize: 12),
          )
        else ...[
          Text(
            s.achievementName((source!['key'] as String?) ?? ''),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppTheme.ivory,
              fontWeight: FontWeight.w800,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (((source!['current'] as num?) ?? 0) /
                      (((source!['target'] as num?) ?? 1) == 0
                          ? 1
                          : ((source!['target'] as num?) ?? 1)))
                  .clamp(0.0, 1.0)
                  .toDouble(),
              minHeight: 8,
              backgroundColor: const Color(0xFF0A111A),
              color: const Color(0xFF4F5E72),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            AppStrings.ltr(
                '${s.exactAmount((source!['current'] as num?) ?? 0)} / ${s.exactAmount((source!['target'] as num?) ?? 0)}'),
            style: const TextStyle(color: AppTheme.sand, fontSize: 12),
          ),
          if (source!['ready'] == true) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: GameButton(
                label: s.claim,
                variant: GameButtonVariant.gold,
                height: 42,
                onTap: onClaim,
              ),
            ),
          ],
          ],
        ],
      ),
    );
  }
}
