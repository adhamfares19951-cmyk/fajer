<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\Purchase;
use App\Models\User;
use App\Models\UserVip;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Milestone 12 — Shop & VIP (CLAUDE.md §16 & §19c).
 *
 * VIP is strictly comfort, slots & cosmetics (free finish threshold, extra loadout slots,
 * auto-help, cosmetic frames/skins) — NEVER combat power or extra hunt arrows.
 */
class ShopVipService
{
    public function __construct(
        private readonly GooglePlayReceiptVerifier $verifier,
    ) {}

    public function ensureVip(User $user): UserVip
    {
        return UserVip::query()->firstOrCreate(
            ['user_id' => $user->id],
            ['points' => 0, 'level' => 0, 'cosmetics' => []],
        );
    }

    public function levelForPoints(int $points): int
    {
        $levels = GameConfig::shopConfig()['vip']['levels'] ?? [];
        $best = 0;
        foreach ($levels as $lvl => $def) {
            if ($points >= (int) $def['points']) {
                $best = max($best, (int) $lvl);
            }
        }

        return $best;
    }

    /** @return array<string, mixed> */
    public function perksForLevel(int $level): array
    {
        $levels = GameConfig::shopConfig()['vip']['levels'] ?? [];

        return $levels[$level] ?? $levels[0] ?? [
            'points' => 0,
            'free_finish_seconds' => GameConfig::freeFinishSeconds(),
            'extra_loadout_slots' => 0,
            'auto_help' => false,
            'frame' => null,
        ];
    }

    /** Free finish threshold in seconds for this user (comfort perk: 180s -> up to 600s). */
    public function freeFinishSecondsFor(User $user): int
    {
        $vip = $user->vip ?? $this->ensureVip($user);
        $perks = $this->perksForLevel((int) $vip->level);

        return (int) ($perks['free_finish_seconds'] ?? GameConfig::freeFinishSeconds());
    }

    /** Claim daily login VIP points (once per kingdom day). */
    public function claimDailyVip(User $user, City $city, ?Carbon $now = null): array
    {
        $now ??= now();
        $tz = $city->kingdom?->timezone ?? GameConfig::map()['timezone'] ?? 'Asia/Riyadh';
        $day = $now->copy()->setTimezone($tz)->format('Y-m-d');
        $pointsToAdd = (int) (GameConfig::shopConfig()['vip']['daily_login_points'] ?? 25);

        return DB::transaction(function () use ($user, $day, $pointsToAdd) {
            $vip = UserVip::query()->where('user_id', $user->id)->lockForUpdate()->first();
            if ($vip === null) {
                $vip = $this->ensureVip($user);
                $vip = UserVip::query()->where('user_id', $user->id)->lockForUpdate()->firstOrFail();
            }

            if ($vip->last_daily_claim_day === $day) {
                throw new GameRuleViolation('already_claimed', 'Daily VIP points already claimed today.');
            }

            $vip->points += $pointsToAdd;
            $vip->level = $this->levelForPoints((int) $vip->points);
            $vip->last_daily_claim_day = $day;
            $this->syncLevelCosmetics($vip);
            $vip->save();

            return [
                'points_gained' => $pointsToAdd,
                'vip_points' => (int) $vip->points,
                'vip_level' => (int) $vip->level,
            ];
        });
    }

    /** Verify a purchase receipt (fake mode in dev, Google Play API in prod) and grant items idempotently. */
    public function verifyAndGrantPurchase(
        User $user,
        string $productId,
        string $purchaseToken,
        ?Carbon $now = null,
    ): array {
        $now ??= now();
        if (! (GameConfig::shopConfig()['billing_enabled'] ?? false)) {
            throw new GameRuleViolation('billing_disabled', 'Purchases are turned off.');
        }

        $products = GameConfig::shopConfig()['products'] ?? [];
        if (! isset($products[$productId])) {
            throw new GameRuleViolation('unknown_product', "Unknown shop product [{$productId}].");
        }

        $product = $products[$productId];
        $isSub = ($product['category'] ?? '') === 'subscription';

        $tokenHash = hash('sha256', $purchaseToken);

        // Reject duplicate receipt tokens before calling external verifier.
        if (Purchase::query()->where('purchase_token_hash', $tokenHash)->exists()) {
            throw new GameRuleViolation('duplicate_receipt', 'This purchase receipt has already been processed.');
        }

        // Enforce monthly cap on limited bundles/cosmetics.
        $monthlyCap = $product['monthly_cap'] ?? null;
        if ($monthlyCap !== null) {
            $monthCount = Purchase::query()
                ->where('user_id', $user->id)
                ->where('product_id', $productId)
                ->where('status', Purchase::STATUS_VERIFIED)
                ->where('created_at', '>=', $now->copy()->startOfMonth())
                ->count();

            if ($monthCount >= (int) $monthlyCap) {
                throw new GameRuleViolation('monthly_cap_reached', 'Monthly purchase limit reached for this item.');
            }
        }

        $verification = $this->verifier->verify($productId, $purchaseToken, $isSub);

        return DB::transaction(function () use ($user, $productId, $purchaseToken, $tokenHash, $product, $verification, $now) {
            if (Purchase::query()->where('purchase_token_hash', $tokenHash)->lockForUpdate()->exists()) {
                throw new GameRuleViolation('duplicate_receipt', 'This purchase receipt has already been processed.');
            }

            $gold = (int) ($product['gold'] ?? 0);
            $vipPoints = (int) ($product['vip_points'] ?? 0);

            if ($gold > 0) {
                app(GoldService::class)->credit(
                    $user->id,
                    $gold,
                    "purchase:{$productId}",
                    "purchase:{$tokenHash}",
                );
            }

            $vip = UserVip::query()->where('user_id', $user->id)->lockForUpdate()->first();
            if ($vip === null) {
                $vip = $this->ensureVip($user);
                $vip = UserVip::query()->where('user_id', $user->id)->lockForUpdate()->firstOrFail();
            }

            $vip->points += $vipPoints;
            $vip->level = $this->levelForPoints((int) $vip->points);

            if (isset($product['subscription_days'])) {
                $base = $vip->hasActiveSubscription() ? $vip->subscription_until->copy() : $now->copy();
                $vip->subscription_until = $base->addDays((int) $product['subscription_days']);
            }

            $cosmetics = $vip->cosmetics ?? [];
            if (! empty($product['cosmetic_frame'])) {
                $cosmetics['frames'] = array_values(array_unique(array_merge($cosmetics['frames'] ?? [], [$product['cosmetic_frame']])));
            }
            if (! empty($product['cosmetic_castle_skin'])) {
                $cosmetics['castle_skins'] = array_values(array_unique(array_merge($cosmetics['castle_skins'] ?? [], [$product['cosmetic_castle_skin']])));
            }
            $vip->cosmetics = $cosmetics;
            $this->syncLevelCosmetics($vip);
            $vip->save();

            $amountCents = (int) round(((float) ($product['price_usd'] ?? 0)) * 100);
            $orderId = $verification['order_id']
                ?? ($verification['raw']['orderId'] ?? ('ORD-'.strtoupper(substr(hash('sha256', $purchaseToken), 0, 16))));

            $purchase = Purchase::query()->create([
                'user_id' => $user->id,
                'platform' => $verification['platform'],
                'product_id' => $productId,
                'amount_cents' => $amountCents,
                'currency' => 'USD',
                'purchase_token' => $purchaseToken,
                'purchase_token_hash' => $tokenHash,
                'order_id' => $orderId,
                'status' => Purchase::STATUS_VERIFIED,
                'gold_granted' => $gold,
                'vip_points_granted' => $vipPoints,
                'payload' => $verification['raw'],
                'verified_at' => $now,
            ]);

            return [
                'purchase_id' => $purchase->id,
                'order_id' => $purchase->order_id,
                'platform' => $purchase->platform,
                'product_id' => $productId,
                'amount_cents' => $amountCents,
                'currency' => 'USD',
                'gold_granted' => $gold,
                'vip_points_granted' => $vipPoints,
                'vip_level' => (int) $vip->level,
            ];
        });
    }

    /** Equip an unlocked cosmetic frame or castle skin (null to clear). */
    public function equipCosmetic(User $user, ?string $frame, ?string $castleSkin): UserVip
    {
        return DB::transaction(function () use ($user, $frame, $castleSkin) {
            $vip = UserVip::query()->where('user_id', $user->id)->lockForUpdate()->first();
            if ($vip === null) {
                $vip = $this->ensureVip($user);
                $vip = UserVip::query()->where('user_id', $user->id)->lockForUpdate()->firstOrFail();
            }

            $this->syncLevelCosmetics($vip);
            $ownedFrames = $vip->cosmetics['frames'] ?? [];
            $ownedSkins = $vip->cosmetics['castle_skins'] ?? [];

            if ($frame !== null && ! in_array($frame, $ownedFrames, true)) {
                throw new GameRuleViolation('cosmetic_locked', 'This frame is not unlocked yet.');
            }
            if ($castleSkin !== null && ! in_array($castleSkin, $ownedSkins, true)) {
                throw new GameRuleViolation('cosmetic_locked', 'This castle skin is not unlocked yet.');
            }

            $vip->equipped_frame = $frame;
            $vip->equipped_castle_skin = $castleSkin;
            $vip->save();

            return $vip;
        });
    }

    /** Full payload for the Shop, VIP & Account Compliance screen. */
    public function present(User $user, City $city, ?Carbon $now = null): array
    {
        $now ??= now();
        $cfg = GameConfig::shopConfig();
        $vip = $this->ensureVip($user);
        $this->syncLevelCosmetics($vip);
        $perks = $this->perksForLevel((int) $vip->level);

        $tz = $city->kingdom?->timezone ?? GameConfig::map()['timezone'] ?? 'Asia/Riyadh';
        $day = $now->copy()->setTimezone($tz)->format('Y-m-d');

        $nextLevel = null;
        foreach ($cfg['vip']['levels'] ?? [] as $lvl => $def) {
            if ((int) $lvl > (int) $vip->level) {
                $nextLevel = ['level' => (int) $lvl, 'points_required' => (int) $def['points']];
                break;
            }
        }

        $monthlyCounts = Purchase::query()
            ->where('user_id', $user->id)
            ->where('status', Purchase::STATUS_VERIFIED)
            ->where('created_at', '>=', $now->copy()->startOfMonth())
            ->selectRaw('product_id, count(*) as cnt')
            ->groupBy('product_id')
            ->pluck('cnt', 'product_id');

        $products = [];
        $billingEnabled = (bool) ($cfg['billing_enabled'] ?? false);
        foreach ($billingEnabled ? ($cfg['products'] ?? []) : [] as $id => $def) {
            $products[] = [
                'id' => $id,
                'category' => $def['category'],
                'price_usd' => $def['price_usd'],
                'gold' => (int) ($def['gold'] ?? 0),
                'vip_points' => (int) ($def['vip_points'] ?? 0),
                'subscription_days' => $def['subscription_days'] ?? null,
                'cosmetic_frame' => $def['cosmetic_frame'] ?? null,
                'cosmetic_castle_skin' => $def['cosmetic_castle_skin'] ?? null,
                'monthly_cap' => $def['monthly_cap'] ?? null,
                'monthly_bought' => (int) ($monthlyCounts[$id] ?? 0),
            ];
        }

        return [
            'billing_enabled' => $billingEnabled,
            'billing_mode' => (string) ($cfg['billing_mode'] ?? 'fake'),
            'privacy_policy_url' => (string) ($cfg['privacy_policy_url'] ?? ''),
            'account_delete_url' => (string) ($cfg['account_delete_url'] ?? ''),
            'terms_url' => (string) ($cfg['terms_url'] ?? ''),
            'vip' => [
                'level' => (int) $vip->level,
                'points' => (int) $vip->points,
                'next_level' => $nextLevel,
                'daily_claimed' => $vip->last_daily_claim_day === $day,
                'daily_points' => (int) ($cfg['vip']['daily_login_points'] ?? 25),
                'subscription_active' => $vip->hasActiveSubscription(),
                'subscription_until' => $vip->subscription_until?->toIso8601String(),
                'perks' => $perks,
                'cosmetics' => [
                    'frames' => array_values($vip->cosmetics['frames'] ?? []),
                    'castle_skins' => array_values($vip->cosmetics['castle_skins'] ?? []),
                    'equipped_frame' => $vip->equipped_frame,
                    'equipped_castle_skin' => $vip->equipped_castle_skin,
                ],
            ],
            'products' => $products,
        ];
    }

    private function syncLevelCosmetics(UserVip $vip): void
    {
        $levels = GameConfig::shopConfig()['vip']['levels'] ?? [];
        $cosmetics = $vip->cosmetics ?? [];
        $frames = $cosmetics['frames'] ?? [];

        foreach ($levels as $lvl => $def) {
            if ((int) $lvl <= (int) $vip->level && ! empty($def['frame'])) {
                $frames[] = $def['frame'];
            }
        }

        $cosmetics['frames'] = array_values(array_unique($frames));
        $vip->cosmetics = $cosmetics;
    }
}
