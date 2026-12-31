import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/clock/server_clock.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';

/// The shield window: items from the bag first, then one gold purchase per cooldown.
/// Completes with true once a shield was raised.
Future<bool> showShieldDialog(BuildContext context, City city, DateTime now) async {
  final cubit = context.read<CityCubit>();
  final choice = await showDialog<({String tier, bool item})>(
    context: context,
    builder: (_) => ShieldDialog(city: city, now: now),
  );
  if (choice == null || !context.mounted) return false;
  if (!choice.item) {
    final s = AppStrings.of(context);
    final sure = await confirmGoldSpend(
      context,
      what: s.fill('spend_gold_shield', s.shieldTier(choice.tier)),
      price: city.shield.tiers.firstWhere((t) => t.key == choice.tier).gold,
      balance: cubit.state.city?.gold ?? city.gold,
    );
    if (!sure) return false;
  }
  await cubit.activateShield(choice.tier, fromBag: choice.item);
  return true;
}

/// An attack or a scout on a player ends the player's own shield, maybe one paid in gold:
/// asks first. True when there is no shield to lose, or the player goes on.
Future<bool> confirmShieldLoss(
  BuildContext context, {
  required String confirmLabel,
}) async {
  final s = AppStrings.of(context);
  final city = context.read<CityCubit>().state.city;
  if (city == null || !city.hasShieldAt(context.read<ServerClock>().now())) {
    return true;
  }
  return confirmAction(
    context,
    title: s.rallyShieldWarningTitle,
    message: s.shieldLossBody,
    confirmLabel: confirmLabel,
  );
}

class ShieldDialog extends StatelessWidget {
  const ShieldDialog({super.key, required this.city, required this.now});

  final City city;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final shield = city.shield;
    final readyAt = shield.purchaseReadyAt;
    final canBuy = readyAt == null || !readyAt.isAfter(now);

    return Kit2Dialog(
      title: s.shield,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (city.hasShieldAt(now))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '${s.shieldActive}: ${s.formatClock(city.shieldUntil!.difference(now))}',
                style: const TextStyle(
                  color: Color(0xFF5CE1E6),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Text(
            s.shieldRules,
            style: const TextStyle(color: AppTheme.sand, fontSize: 12),
          ),
          const SizedBox(height: 10),
          for (final tier in shield.tiers.where((t) => t.owned > 0))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GameButton(
                label:
                    '${s.shieldUse} · ${s.shieldTier(tier.key)} ${AppStrings.ltr('×${tier.owned}')}',
                icon: Icons.shield,
                variant: GameButtonVariant.green,
                height: 42,
                onTap: () =>
                    Navigator.of(context).pop((tier: tier.key, item: true)),
              ),
            ),
          for (final tier in shield.tiers)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GameButton(
                label: '${s.shieldTier(tier.key)} · ${s.exactAmount(tier.gold)} ${s.gold}',
                leading: const CurrencyIcon.gold(),
                height: 42,
                onTap: canBuy
                    ? () => Navigator.of(context)
                        .pop((tier: tier.key, item: false))
                    : null,
              ),
            ),
          if (!canBuy)
            Text(
              s.shieldNextPurchase(s.formatClock(readyAt.difference(now))),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.sand, fontSize: 12),
            ),
        ],
      ),
    );
  }
}
