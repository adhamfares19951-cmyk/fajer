import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../auth/bloc/auth_cubit.dart';
import '../bloc/city_cubit.dart';

enum ShopVipTab { shop, vip, account }

Future<void> showShopVipScreen(
  BuildContext context, {
  ShopVipTab initialTab = ShopVipTab.shop,
}) {
  final cityCubit = context.read<CityCubit>();
  final authCubit = context.read<AuthCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: cityCubit),
          BlocProvider.value(value: authCubit),
        ],
        child: ShopVipScreen(initialTab: initialTab),
      ),
    ),
  );
}

class ShopVipScreen extends StatefulWidget {
  const ShopVipScreen({super.key, this.initialTab = ShopVipTab.shop});

  final ShopVipTab initialTab;

  @override
  State<ShopVipScreen> createState() => _ShopVipScreenState();
}

class _ShopVipScreenState extends State<ShopVipScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await context.read<CityCubit>().fetchShop();
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _buyProduct(String productId) async {
    final token =
        'dev_${productId}_${DateTime.now().millisecondsSinceEpoch}';
    final updated = await context.read<CityCubit>().verifyPurchase(
          productId: productId,
          purchaseToken: token,
        );
    if (mounted && updated != null) {
      setState(() => _data = updated);
    }
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final s = AppStrings.of(context);
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.panel,
        title: Text(
          s.deleteAccount,
          style: const TextStyle(color: Color(0xFFFF8A80), fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.deleteAccountWarn, style: const TextStyle(color: AppTheme.sand, fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: InputDecoration(
                labelText: s.password,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFB33A2E)),
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text(s.confirmDelete, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    controller.dispose();

    if (password == null || password.isEmpty || !context.mounted) return;
    final deleted = await context.read<CityCubit>().deleteAccount(password);
    if (deleted && context.mounted) {
      Navigator.of(context).pop();
      context.read<AuthCubit>().logout();
    }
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
      child: DefaultTabController(
        length: 3,
        initialIndex: widget.initialTab.index,
        child: GameScreenScaffold(
          bgKey: 'shop',
          scrimOpacity: 0.32,
          useSafeArea: false,
          appBar: AppBar(
            backgroundColor: AppTheme.panel,
            foregroundColor: AppTheme.ivory,
            title: Text(
              s.shopVipTitle,
              style: const TextStyle(color: AppTheme.gold, fontWeight: FontWeight.w800),
            ),
            actions: [
              IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
            ],
            bottom: TabBar(
              indicatorColor: AppTheme.gold,
              labelColor: AppTheme.gold,
              unselectedLabelColor: AppTheme.sand,
              tabs: [
                Tab(text: s.tabShop),
                Tab(text: s.tabVip),
                Tab(text: s.tabAccount),
              ],
            ),
          ),
          body: _loading || _data == null
              ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
              : TabBarView(
                  children: [
                    _buildShopTab(context, _data!),
                    _buildVipTab(context, _data!),
                    _buildAccountTab(context, _data!),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildShopTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final isFake = (data['billing_mode'] as String?) == 'fake';
    final products = (data['products'] as List? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: [
        if (isFake)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsetsDirectional.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF3A2A10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.gold),
            ),
            child: Text(
              s.billingFakeBanner,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFF3CF7A), fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        for (final p in products) ...[
          _card(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.productName((p['id'] as String?) ?? ''),
                        style: const TextStyle(
                          color: AppTheme.ivory,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'VIP +${p['vip_points'] ?? 0} · \$${p['price_usd'] ?? ''}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(color: AppTheme.sand, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                ElevatedButton(
                  onPressed: () => _buyProduct((p['id'] as String?) ?? ''),
                  child: Text(isFake ? s.buyTestButton : s.buyButton),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildVipTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final vip = (data['vip'] as Map<String, dynamic>?) ?? const {};
    final perks = (vip['perks'] as Map<String, dynamic>?) ?? const {};
    final dailyClaimed = (vip['daily_claimed'] as bool?) ?? false;
    final freeFinishMin = (((perks['free_finish_seconds'] as num?)?.toInt() ?? 180) / 60).round();

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'VIP ${vip['level'] ?? 0}  (${vip['points'] ?? 0} pts)',
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  color: Color(0xFFF3CF7A),
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                s.vipComfortNote,
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Text(
                '${s.vipFreeFinish}: $freeFinishMin min',
                style: const TextStyle(color: AppTheme.ivory, fontSize: 13),
              ),
              Text(
                '${s.vipExtraLoadouts}: +${perks['extra_loadout_slots'] ?? 0}',
                style: const TextStyle(color: AppTheme.ivory, fontSize: 13),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: dailyClaimed
                    ? null
                    : () async {
                        final updated =
                            await context.read<CityCubit>().claimDailyVip();
                        if (mounted && updated != null) {
                          setState(() => _data = updated);
                        }
                      },
                child: Text('${s.vipDailyClaim} (+${vip['daily_points'] ?? 25})'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccountTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final privacyUrl = (data['privacy_policy_url'] as String?) ?? '';

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.privacyPolicy,
                style: const TextStyle(
                  color: AppTheme.gold,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 6),
              SelectableText(
                privacyUrl,
                textDirection: TextDirection.ltr,
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.deleteAccount,
                style: const TextStyle(
                  color: Color(0xFFFF8A80),
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                s.deleteAccountWarn,
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFB33A2E),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _confirmDeleteAccount(context),
                icon: const Icon(Icons.delete_forever),
                label: Text(s.deleteAccount),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsetsDirectional.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF152232),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x55D9A441)),
        ),
        child: child,
      );
}
