<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\HeroRecruitState;
use App\Models\InventoryItem;
use App\Models\RewardGrant;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Facades\DB;

/**
 * Unified atomic reward distributor with `reward_grants` idempotency protection (Batch 24a).
 * Grants resources, gold (via GoldService), items, materials, gems, summon seals, and universal shards
 * all-or-nothing inside a single DB transaction.
 */
class RewardService
{
    public function __construct(
        private readonly ResourceService $resources,
        private readonly GoldService $gold,
        private readonly EmirService $emir,
        private readonly GemService $gems,
        private readonly ShieldService $shields,
        private readonly HeroService $heroes,
    ) {}

    /**
     * Atomically grant a reward bundle once per $idempotencyKey.
     *
     * Supported bundle formats:
     * - `resources`: ['wheat' => int, 'wood' => int, 'stone' => int, 'dinar' => int, 'iron' => int]
     *   (or flat resource keys at the top level for tutorial/starter bundles)
     * - `gold`: int
     * - `items`: ['item_key' => int]
     * - `materials`: int (random drops) OR list of ['material_key', 'quality', 'quantity']
     * - `gems`: int (random grade-1 drops) OR list of ['gem_key', 'grade', 'quantity']
     * - `summon_seals`: int
     * - `universal_shards`: int
     *
     * @param  array<string, mixed>  $bundle
     * @return array<string, mixed>
     */
    public function grant(
        City $city,
        array $bundle,
        string $reason,
        string $idempotencyKey,
        ?Model $ref = null,
        bool $flatResourceKeys = false,
        int $materialGreenChance = 25,
    ): array {
        if ($idempotencyKey === '') {
            throw new \InvalidArgumentException('Reward idempotency key is required.');
        }

        return DB::transaction(function () use (
            $city,
            $bundle,
            $reason,
            $idempotencyKey,
            $ref,
            $flatResourceKeys,
            $materialGreenChance,
        ) {
            $existing = RewardGrant::query()
                ->where('idempotency_key', $idempotencyKey)
                ->lockForUpdate()
                ->first();
            if ($existing !== null) {
                return (array) $existing->granted;
            }

            $granted = [];
            $knownResources = GameConfig::resourceTypes();

            // 1) Resources (nested `resources` map or flat top-level keys).
            if (is_array($bundle['resources'] ?? null)) {
                foreach ($bundle['resources'] as $res => $amount) {
                    $amt = (int) $amount;
                    $resKey = (string) $res;
                    if ($amt > 0 && in_array($resKey, $knownResources, true)) {
                        $this->resources->change($city, $resKey, $amt, $reason, $ref);
                        $granted['resources'][$resKey] = (int) ($granted['resources'][$resKey] ?? 0) + $amt;
                    }
                }
            }
            if ($flatResourceKeys) {
                foreach ($knownResources as $resKey) {
                    $amt = (int) ($bundle[$resKey] ?? 0);
                    if ($amt > 0) {
                        $this->resources->change($city, $resKey, $amt, $reason, $ref);
                        $granted[$resKey] = $amt;
                    }
                }
            }

            // 2) Gold (exclusively via GoldService).
            $goldAmt = (int) ($bundle['gold'] ?? 0);
            if ($goldAmt > 0) {
                $this->gold->credit(
                    $city->user_id,
                    $goldAmt,
                    $reason,
                    "reward:{$idempotencyKey}:gold",
                    $ref,
                );
                $granted['gold'] = $goldAmt;
            }

            // 3) Materials (count of random drops OR explicit list).
            $materials = $bundle['materials'] ?? null;
            if (is_int($materials) && $materials > 0) {
                $families = GameConfig::materialFamilies();
                $mats = [];
                for ($i = 0; $i < $materials; $i++) {
                    $mat = $families[random_int(0, count($families) - 1)];
                    $qual = random_int(1, 100) <= $materialGreenChance ? 'green' : 'grey';
                    $this->emir->grantMaterial($city, $mat, $qual, 1);
                    $mats[] = ['material_key' => $mat, 'quality' => $qual, 'quantity' => 1];
                }
                $granted['materials'] = $mats;
            } elseif (is_array($materials) && $materials !== []) {
                $mats = [];
                foreach ($materials as $m) {
                    if (! is_array($m)) {
                        continue;
                    }
                    $key = (string) ($m['material_key'] ?? '');
                    $qual = (string) ($m['quality'] ?? 'grey');
                    $qty = (int) ($m['quantity'] ?? 1);
                    if ($key !== '' && $qty > 0) {
                        $this->emir->grantMaterial($city, $key, $qual, $qty);
                        $mats[] = ['material_key' => $key, 'quality' => $qual, 'quantity' => $qty];
                    }
                }
                if ($mats !== []) {
                    $granted['materials'] = $mats;
                }
            }

            // 4) Gems (count of random grade-1 drops OR explicit list).
            $gems = $bundle['gems'] ?? null;
            if (is_int($gems) && $gems > 0) {
                $gemTypes = array_keys(GameConfig::gemsConfig()['types']);
                $out = [];
                if ($gemTypes !== []) {
                    for ($i = 0; $i < $gems; $i++) {
                        $gKey = $gemTypes[random_int(0, count($gemTypes) - 1)];
                        $this->gems->grantGem($city, $gKey, 1, 1);
                        $out[] = ['gem_key' => $gKey, 'grade' => 1, 'quantity' => 1];
                    }
                }
                if ($out !== []) {
                    $granted['gems'] = $out;
                }
            } elseif (is_array($gems) && $gems !== []) {
                $out = [];
                foreach ($gems as $g) {
                    if (! is_array($g)) {
                        continue;
                    }
                    $key = (string) ($g['gem_key'] ?? '');
                    $grade = (int) ($g['grade'] ?? 1);
                    $qty = (int) ($g['quantity'] ?? 1);
                    if ($key !== '' && $qty > 0) {
                        $this->gems->grantGem($city, $key, $grade, $qty);
                        $out[] = ['gem_key' => $key, 'grade' => $grade, 'quantity' => $qty];
                    }
                }
                if ($out !== []) {
                    $granted['gems'] = $out;
                }
            }

            // 5) Universal shards.
            $universal = (int) ($bundle['universal_shards'] ?? 0);
            if ($universal > 0) {
                $state = HeroRecruitState::query()->lockForUpdate()->firstOrCreate(
                    ['city_id' => $city->id],
                    [
                        'advanced_pity' => 0,
                        'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                        'summon_seals' => (int) (GameConfig::heroesConfig()['starting_summon_seals'] ?? 5),
                    ],
                );
                $state->universal_shards += $universal;
                $state->save();
                $granted['universal_shards'] = $universal;
            }

            // 6) Summon seals.
            $seals = (int) ($bundle['summon_seals'] ?? 0);
            if ($seals > 0) {
                $this->heroes->grantSummonSeals($city, $seals);
                $granted['summon_seals'] = $seals;
            }

            // 7) Inventory items (shields via ShieldService, other catalog items directly).
            if (is_array($bundle['items'] ?? null)) {
                $shieldKeys = array_map(ShieldService::itemKey(...), array_keys(GameConfig::map()['shields']));
                $catalog = config('game.items.catalog', []);
                foreach ($bundle['items'] as $itemKey => $quantity) {
                    $qty = (int) $quantity;
                    $key = (string) $itemKey;
                    if ($qty < 1) {
                        throw new GameRuleViolation('invalid_item_quantity', "Invalid quantity for item [{$key}].");
                    }
                    if (in_array($key, $shieldKeys, true)) {
                        $this->shields->grant($city, $key, $qty);
                    } elseif (is_array($catalog) && array_key_exists($key, $catalog)) {
                        InventoryItem::query()
                            ->firstOrCreate(['city_id' => $city->id, 'item_key' => $key], ['quantity' => 0])
                            ->increment('quantity', $qty);
                    } else {
                        throw new GameRuleViolation('unknown_item', "Unknown item [{$key}].");
                    }
                    $granted['items'][$key] = $qty;
                }
            }

            RewardGrant::create([
                'user_id' => $city->user_id,
                'city_id' => $city->id,
                'idempotency_key' => $idempotencyKey,
                'reason' => $reason,
                'bundle' => $bundle,
                'granted' => $granted,
                'ref_type' => $ref?->getMorphClass(),
                'ref_id' => $ref?->getKey(),
            ]);

            return $granted;
        });
    }
}
