import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/art/game_art.dart';
import '../../../core/config.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../auth/bloc/auth_cubit.dart';
import '../bloc/city_cubit.dart';
import 'delete_account.dart';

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
  late ShopVipTab _tab = widget.initialTab;
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _hasError = false;
  String? _errorCode;
  bool _errorNetwork = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _hasError = false;
    });
    try {
      final res = await context.read<CityCubit>().fetchShop();
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
        _hasError = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (_data != null) {
        setState(() => _loading = false);
        final s = AppStrings.of(context);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(s.error(e.code, network: e.isNetwork)),
            backgroundColor: const Color(0xFFB33A2E),
          ));
      } else {
        setState(() {
          _loading = false;
          _hasError = true;
          _errorCode = e.code;
          _errorNetwork = e.isNetwork;
        });
      }
    } catch (_) {
      if (!mounted) return;
      if (_data != null) {
        setState(() => _loading = false);
        final s = AppStrings.of(context);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(s.error(null, network: true)),
            backgroundColor: const Color(0xFFB33A2E),
          ));
      } else {
        setState(() {
          _loading = false;
          _hasError = true;
          _errorCode = null;
          _errorNetwork = true;
        });
      }
    }
  }

  Future<void> _buyProduct(String productId) async {
    final token = 'dev_${productId}_${DateTime.now().millisecondsSinceEpoch}';
    final updated = await context.read<CityCubit>().verifyPurchase(
          productId: productId,
          purchaseToken: token,
        );
    if (mounted && updated != null) {
      setState(() => _data = updated);
    }
  }

  String _productArt(Map<String, dynamic> p) {
    final id = (p['id'] as String?) ?? '';
    final cat = (p['category'] as String?) ?? '';
    if (id == 'monthly_andalus_pass' || cat == 'subscription') {
      return GameArt.shop('pass');
    }
    if (id == 'gold_pouch_100' || id == 'gold_small') {
      return GameArt.shop('gold_1');
    }
    if (id == 'gold_chest_500') return GameArt.shop('gold_3');
    if (id == 'speedup_bundle_small' || cat == 'bundle') {
      return GameArt.shop('bundle');
    }
    if (id == 'frame_alhambra_gold') return GameArt.shop('crown');
    if (id == 'castle_skin_zahra') {
      return GameArt.palaceByLevel(25, castleSkin: 'zahra_marble');
    }
    if (cat == 'gold') return GameArt.shop('gold_2');
    return GameArt.shop('gift');
  }

  GameRarity _productRarity(Map<String, dynamic> p) {
    final cat = (p['category'] as String?) ?? '';
    return switch (cat) {
      'subscription' => GameRarity.epic,
      'cosmetic' => GameRarity.legendary,
      'bundle' => GameRarity.rare,
      _ => GameRarity.legendary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final gold = context.watch<CityCubit>().state.city?.gold ?? 0;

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
        title: _tab == ShopVipTab.vip
            ? s.tabVip
            : (_tab == ShopVipTab.account ? s.tabAccount : s.tabShop),
        trailing: Kit2GoldBalance(gold: gold),
        tabs: Kit2Tabs<ShopVipTab>(
          current: _tab,
          items: [
            (value: ShopVipTab.shop, label: s.tabShop, count: 0),
            (value: ShopVipTab.vip, label: s.tabVip, count: 0),
            (value: ShopVipTab.account, label: s.tabAccount, count: 0),
          ],
          onChanged: (t) => setState(() => _tab = t),
        ),
        body: _data != null
            ? switch (_tab) {
                ShopVipTab.shop => _buildShopTab(context, _data!),
                ShopVipTab.vip => _buildVipTab(context, _data!),
                ShopVipTab.account => _buildAccountTab(context, _data!),
              }
            : (_hasError && !_loading)
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0E1A28),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0x66D9A441)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Icon(
                              Icons.cloud_off_rounded,
                              size: 36,
                              color: Kit2Colors.title,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              s.error(_errorCode, network: _errorNetwork),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontSize: 13.5,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 14),
                            GameButton(
                              key: const ValueKey('load_retry_button'),
                              label: s.retry,
                              icon: Icons.refresh,
                              variant: GameButtonVariant.gold,
                              height: 42,
                              onTap: _load,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : const Center(
                    child: CircularProgressIndicator(color: AppTheme.gold),
                  ),
      ),
    );
  }

  Widget _buildShopTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    // Real-money purchases are a server switch; off means nothing to sell here.
    if (data['billing_enabled'] != true) {
      return Column(
        children: [
          Expanded(child: Kit2Empty(s.shopClosed)),
          _fairPlayFooter(s),
        ],
      );
    }

    final isFake = (data['billing_mode'] as String?) == 'fake';
    final products = (data['products'] as List? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    final monthly = products
        .where((p) =>
            p['id'] == 'monthly_andalus_pass' ||
            p['category'] == 'subscription')
        .toList();
    final others = products
        .where((p) =>
            p['id'] != 'monthly_andalus_pass' &&
            p['category'] != 'subscription')
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      children: [
        if (isFake)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF3A2A10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Kit2Colors.line),
            ),
            child: Text(
              s.billingFakeBanner,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Kit2Colors.title,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        // Wide featured Monthly Pass card at top
        for (final p in monthly) ...[
          _buildMonthlyPassCard(s, p, isFake: isFake),
          const SizedBox(height: 12),
        ],
        // Grid of other server-configured shop items (no free daily box, no gold-priced items)
        if (others.isNotEmpty)
          TileGrid(
            columns: 2,
            gap: 10,
            children: [
              for (final p in others) _buildShopItemCard(s, p, isFake: isFake),
            ],
          ),
        const SizedBox(height: 12),
        _fairPlayFooter(s),
      ],
    );
  }

  Widget _buildMonthlyPassCard(
    AppStrings s,
    Map<String, dynamic> p, {
    required bool isFake,
  }) {
    final id = (p['id'] as String?) ?? '';
    final gold = (p['gold'] as num?)?.toInt() ?? 0;
    final vipPts = (p['vip_points'] as num?)?.toInt() ?? 0;
    final days = (p['subscription_days'] as num?)?.toInt();
    final priceUsd = p['price_usd'];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF2B1C47), Color(0xFF141730)],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Kit2Colors.line, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox.square(
                dimension: 58,
                child: ItemTile(
                  picture: _productArt(p),
                  name: s.productName(id),
                  rarity: GameRarity.epic,
                  bottom: days != null ? s.shopDays(days) : null,
                  fallbackIcon: Icons.workspace_premium,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.productName(id),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (gold > 0) '${s.exactAmount(gold)} ${s.gold}',
                        if (vipPts > 0) 'VIP +$vipPts',
                        if (priceUsd != null && '$priceUsd'.isNotEmpty)
                          '\$$priceUsd',
                      ].join(' · '),
                      style: const TextStyle(
                        color: AppTheme.ivory,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GameButton(
            label: isFake ? s.buyTestButton : s.buyButton,
            variant: GameButtonVariant.gold,
            height: 40,
            onTap: () => _buyProduct(id),
          ),
        ],
      ),
    );
  }

  Widget _buildShopItemCard(
    AppStrings s,
    Map<String, dynamic> p, {
    required bool isFake,
  }) {
    final id = (p['id'] as String?) ?? '';
    final gold = (p['gold'] as num?)?.toInt() ?? 0;
    final vipPts = (p['vip_points'] as num?)?.toInt() ?? 0;
    final priceUsd = p['price_usd'];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1A28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x66D9A441)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 68,
            child: ItemTile(
              picture: _productArt(p),
              name: s.productName(id),
              rarity: _productRarity(p),
              bottom: gold > 0 ? s.compactAmount(gold) : null,
              fallbackIcon: Icons.shopping_bag,
            ),
          ),
          const SizedBox(height: 6),
          TwoLineName(s.productName(id), fontSize: 12),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              [
                if (vipPts > 0) 'VIP +$vipPts',
                if (priceUsd != null && '$priceUsd'.isNotEmpty) '\$$priceUsd',
              ].join(' · '),
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                color: AppTheme.sand,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: GameButton(
              label: isFake ? s.buyTestButton : s.buyButton,
              variant: GameButtonVariant.gold,
              height: 36,
              onTap: () => _buyProduct(id),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fairPlayFooter(AppStrings s) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Text(
          s.shopFairPlay,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppTheme.sand,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _buildVipTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final vip = (data['vip'] as Map<String, dynamic>?) ?? const {};
    final level = (vip['level'] as num?)?.toInt() ?? 0;
    final points = (vip['points'] as num?)?.toInt() ?? 0;
    final nextLevel = vip['next_level'] as Map<String, dynamic>?;
    final nextLvlNum = (nextLevel?['level'] as num?)?.toInt();
    final nextReq = (nextLevel?['points_required'] as num?)?.toInt();
    final nextPerks = nextLevel?['perks'] as Map<String, dynamic>?;
    final perks = (vip['perks'] as Map<String, dynamic>?) ?? const {};
    final dailyClaimed = (vip['daily_claimed'] as bool?) ?? false;
    final dailyPts = (vip['daily_points'] as num?)?.toInt() ?? 25;

    final freeFinishMin =
        (((perks['free_finish_seconds'] as num?)?.toInt() ?? 180) / 60).round();
    final extraLoadouts = (perks['extra_loadout_slots'] as num?)?.toInt() ?? 0;
    final autoHelp = (perks['auto_help'] as bool?) ?? false;
    final frame = perks['frame'] as String?;

    final nextFreeFinishMin = nextPerks?['free_finish_seconds'] != null
        ? (((nextPerks!['free_finish_seconds'] as num).toInt()) / 60).round()
        : null;
    final nextExtraLoadouts =
        (nextPerks?['extra_loadout_slots'] as num?)?.toInt();
    final nextAutoHelp = nextPerks?['auto_help'] as bool?;
    final nextFrame = nextPerks?['frame'] as String?;

    final barRatio = nextReq == null || nextReq <= 0
        ? 1.0
        : (points / nextReq).clamp(0.0, 1.0);

    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        // Big VIP stage on inside_palace
        Kit2Banner(
          picture: GameArt.buildingInterior('palace')!,
          height: 150,
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'VIP $level',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      color: Kit2Colors.title,
                      fontSize: 38,
                      fontWeight: FontWeight.w900,
                      shadows: [
                        Shadow(color: Colors.black, blurRadius: 8),
                        Shadow(color: Color(0x99D9A441), blurRadius: 16),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Kit2Bar(
                      height: 8,
                      parts: [(barRatio, Kit2Colors.line)],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    nextReq != null
                        ? '${s.exactAmount(points)} / ${s.exactAmount(nextReq)}'
                        : '${s.exactAmount(points)} · ${s.vipMaxReached}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Daily VIP chest card
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1A28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: dailyClaimed
                        ? const Color(0x44D9A441)
                        : Kit2Colors.line,
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 50,
                      child: ItemTile(
                        picture: GameArt.shop('gift'),
                        name: s.vipDailyChestTitle,
                        rarity: dailyClaimed
                            ? GameRarity.common
                            : GameRarity.legendary,
                        fallbackIcon: Icons.card_giftcard,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.vipDailyChestTitle,
                            style: const TextStyle(
                              color: Kit2Colors.title,
                              fontWeight: FontWeight.w900,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            'VIP ${AppStrings.ltr('+$dailyPts')}',
                            style: const TextStyle(
                              color: AppTheme.sand,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 112,
                      child: GameButton(
                        label: s.claim,
                        variant: GameButtonVariant.green,
                        height: 40,
                        enabled: !dailyClaimed,
                        onTap: () async {
                          final updated =
                              await context.read<CityCubit>().claimDailyVip();
                          if (mounted && updated != null) {
                            setState(() => _data = updated);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Current vs Next VIP comparison table (hide next column if server omits next_level.perks)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1A28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0x44D9A441)),
                ),
                child: Builder(
                  builder: (_) {
                    final showNext =
                        nextPerks != null && nextPerks.isNotEmpty;
                    return Column(
                      children: [
                        _vipTableRow(
                          s.vipPerkHeader,
                          'VIP $level',
                          showNext && nextLvlNum != null
                              ? 'VIP $nextLvlNum'
                              : null,
                          header: true,
                        ),
                        const Divider(color: Color(0x33D9A441), height: 12),
                        _vipTableRow(
                          s.vipFreeFinish,
                          s.span(Duration(minutes: freeFinishMin)),
                          showNext
                              ? (nextFreeFinishMin != null
                                  ? s.span(
                                      Duration(minutes: nextFreeFinishMin))
                                  : '—')
                              : null,
                        ),
                        _vipTableRow(
                          s.vipExtraLoadouts,
                          AppStrings.ltr('+$extraLoadouts'),
                          showNext
                              ? (nextExtraLoadouts != null
                                  ? AppStrings.ltr('+$nextExtraLoadouts')
                                  : '—')
                              : null,
                        ),
                        _vipTableRow(
                          s.vipAutoHelp,
                          autoHelp ? s.vipYes : s.vipNo,
                          showNext
                              ? (nextAutoHelp != null
                                  ? (nextAutoHelp ? s.vipYes : s.vipNo)
                                  : '—')
                              : null,
                        ),
                        _vipTableRow(
                          s.vipFrame,
                          _formatVipFrame(s, frame),
                          showNext ? _formatVipFrame(s, nextFrame) : null,
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Text(
                s.vipComfortNote,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.sand,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatVipFrame(AppStrings s, String? frame) {
    if (frame == null || frame.isEmpty) return '—';
    if (frame.startsWith('frame_vip_')) {
      return AppStrings.ltr('VIP ${frame.substring('frame_vip_'.length)}');
    }
    return s.vipYes;
  }

  Widget _vipTableRow(
    String label,
    String currentVal,
    String? nextVal, {
    bool header = false,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: Text(
                label,
                style: TextStyle(
                  color: header ? Kit2Colors.title : AppTheme.ivory,
                  fontWeight: header ? FontWeight.w900 : FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    currentVal,
                    maxLines: 1,
                    style: TextStyle(
                      color: header ? Kit2Colors.title : AppTheme.ivory,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ),
            if (nextVal != null)
              Expanded(
                flex: 3,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      nextVal,
                      maxLines: 1,
                      style: TextStyle(
                        color: header ? Kit2Colors.title : Kit2Colors.mine,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _buildAccountTab(BuildContext context, Map<String, dynamic> data) {
    final s = AppStrings.of(context);
    final privacyUrl = AppConfig.privacyPolicyUrl(
      (data['privacy_policy_url'] as String?) ?? '',
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      children: [
        Kit2Section(s.privacyPolicy),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1A28),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0x44D9A441)),
          ),
          child: SelectableText(
            privacyUrl,
            textDirection: TextDirection.ltr,
            style: const TextStyle(color: AppTheme.sand, fontSize: 12),
          ),
        ),
        const SizedBox(height: 12),
        Kit2Section(s.deleteAccount),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1A28),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0x66D9534F)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.deleteAccountWarn,
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
              const SizedBox(height: 12),
              GameButton(
                label: s.deleteAccount,
                icon: Icons.delete_forever,
                variant: GameButtonVariant.red,
                onTap: () => deleteAccountFlow(context),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
