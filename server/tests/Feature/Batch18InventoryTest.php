<?php

namespace Tests\Feature;

use App\Game\Services\AccountDeletionService;
use App\Models\CityResource;
use App\Models\InventoryItem;
use App\Models\Kingdom;
use App\Models\March;
use App\Models\TimedAction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Batch18InventoryTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(string $email = 'bag18@andalus.test'): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $tag = substr(md5($email), 0, 6);
        $this->postJson('/api/v1/auth/register', [
            'name' => "أمير {$tag}",
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
            'device_id' => 'dev-'.md5($email),
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        Sanctum::actingAs($user);

        return [$user, $user->currentCity()];
    }

    public function test_inventory_list_shows_catalog_and_hides_zero_quantity_items(): void
    {
        [, $city] = $this->createPlayer('list@andalus.test');

        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'speedup_15m', 'quantity' => 3]);
        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'chest_wheat_small', 'quantity' => 2]);
        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'shield_8h', 'quantity' => 0]);

        $res = $this->getJson('/api/v1/inventory')->assertOk();
        $res->assertJsonCount(2, 'items');

        $items = collect($res->json('items'))->keyBy('item_key');
        $this->assertSame('speedup', $items['speedup_15m']['category']);
        $this->assertSame(15, $items['speedup_15m']['minutes']);
        $this->assertSame(3, $items['speedup_15m']['quantity']);
        $this->assertSame('resource_chest', $items['chest_wheat_small']['category']);
        $this->assertFalse($items->has('shield_8h'));
    }

    public function test_bag_lists_each_kind_from_the_smallest_to_the_largest(): void
    {
        [, $city] = $this->createPlayer('order@andalus.test');

        foreach (['chest_wood_500k', 'chest_wheat_5m', 'chest_wheat_500k', 'chest_wheat_small', 'chest_wheat_50k',
            'chest_wood_50k', 'chest_resources_medium', 'chest_resources_small', 'speedup_60m', 'speedup_5m',
            'speedup_15m', 'shield_3d', 'shield_24h', 'shield_8h'] as $key) {
            InventoryItem::create(['city_id' => $city->id, 'item_key' => $key, 'quantity' => 1]);
        }

        $keys = array_column($this->getJson('/api/v1/inventory')->assertOk()->json('items'), 'item_key');

        $this->assertSame([
            'chest_wheat_small', 'chest_wheat_50k', 'chest_wheat_500k', 'chest_wheat_5m',
            'chest_wood_50k', 'chest_wood_500k',
            'chest_resources_small', 'chest_resources_medium',
            'shield_8h', 'shield_24h', 'shield_3d',
            'speedup_5m', 'speedup_15m', 'speedup_60m',
        ], $keys);
    }

    public function test_use_speedup_reduces_running_timer_clamped_to_now_and_decrements_atomically(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-26 12:00:00'));

        try {
            [, $city] = $this->createPlayer('speedup@andalus.test');
            InventoryItem::create(['city_id' => $city->id, 'item_key' => 'speedup_15m', 'quantity' => 1]);

            $action = TimedAction::create([
                'city_id' => $city->id,
                'type' => 'building',
                'payload' => ['building_type' => 'palace', 'plot' => 0, 'to_level' => 2],
                'started_at' => now(),
                'finishes_at' => now()->addMinutes(25),
                'status' => TimedAction::STATUS_PENDING,
            ]);

            $this->postJson('/api/v1/inventory/use', [
                'item_key' => 'speedup_15m',
                'target' => ['action_id' => $action->id, 'type' => 'building'],
            ])->assertOk()
                ->assertJsonPath('used_item.category', 'speedup')
                ->assertJsonPath('used_item.minutes', 15);

            // Reduced from +25m to +10m, quantity decremented to 0.
            $this->assertSame('2026-12-26 12:10:00', $action->fresh()->finishes_at->format('Y-m-d H:i:s'));
            $this->assertSame(0, (int) InventoryItem::where('city_id', $city->id)->where('item_key', 'speedup_15m')->value('quantity'));

            // Second use fails with 422 not_enough_items (atomic decrement).
            $this->postJson('/api/v1/inventory/use', [
                'item_key' => 'speedup_15m',
                'target' => ['action_id' => $action->id],
            ])->assertStatus(422)->assertJsonPath('code', 'not_enough_items');
        } finally {
            Carbon::setTestNow();
        }
    }

    public function test_speedup_works_on_a_real_upgrade_named_as_the_city_names_it(): void
    {
        [, $city] = $this->createPlayer('realspeed@andalus.test');
        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'speedup_5m', 'quantity' => 1]);
        $city->buildings()->where('type', 'palace')->update(['level' => 3]);
        $city->update(['palace_level' => 3]);
        CityResource::where('city_id', $city->id)->update(['amount' => 1_000_000, 'capacity' => 2_000_000]);

        $palace = $city->buildings()->where('type', 'palace')->first();
        $started = $this->postJson("/api/v1/city/buildings/{$palace->id}/upgrade")->assertOk()->json('actions.0');
        // The app sends exactly this name (inventory_screen.dart).
        $this->assertSame('building_upgrade', $started['type']);

        $this->postJson('/api/v1/inventory/use', [
            'item_key' => 'speedup_5m',
            'target' => ['action_id' => $started['id'], 'type' => $started['type']],
        ])->assertOk();
    }

    public function test_use_resource_chest_grants_resources_and_decrements_quantity(): void
    {
        [, $city] = $this->createPlayer('chest@andalus.test');
        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'chest_resources_small', 'quantity' => 1]);

        $wheatBefore = (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount');

        $this->postJson('/api/v1/inventory/use', [
            'item_key' => 'chest_resources_small',
        ])->assertOk()
            ->assertJsonPath('used_item.category', 'resource_chest')
            ->assertJsonPath('used_item.reward.resources.wheat', 1000);

        $wheatAfter = (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount');
        $this->assertGreaterThanOrEqual($wheatBefore + 1000, $wheatAfter);
        $this->assertSame(0, (int) InventoryItem::where('city_id', $city->id)->where('item_key', 'chest_resources_small')->value('quantity'));
    }

    public function test_use_shield_delegates_to_shield_service_and_blocks_while_attacking(): void
    {
        [$user, $city] = $this->createPlayer('shield_bag@andalus.test');
        $city->update(['shield_until' => null, 'newbie_shield' => false]);
        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'shield_8h', 'quantity' => 2]);

        // Active attack_city march must block raising a shield from bag.
        $march = March::create([
            'city_id' => $city->id,
            'purpose' => 'attack_city',
            'formation' => 'balanced',
            'from_x' => $city->x,
            'from_y' => $city->y,
            'to_x' => $city->x + 5,
            'to_y' => $city->y,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 10]],
            'departs_at' => now(),
            'arrives_at' => now()->addMinutes(5),
            'status' => March::STATUS_MARCHING,
        ]);

        $this->postJson('/api/v1/inventory/use', ['item_key' => 'shield_8h'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'shield_while_attacking');
        $this->assertSame(2, (int) InventoryItem::where('city_id', $city->id)->where('item_key', 'shield_8h')->value('quantity'));

        // Once march is done, shield activates cleanly and decrements to 1.
        $march->update(['status' => March::STATUS_DONE]);

        $this->postJson('/api/v1/inventory/use', ['item_key' => 'shield_8h'])
            ->assertOk()
            ->assertJsonPath('used_item.category', 'shield')
            ->assertJsonPath('used_item.hours', 8);

        $this->assertTrue($city->fresh()->hasShield());
        $this->assertSame(1, (int) InventoryItem::where('city_id', $city->id)->where('item_key', 'shield_8h')->value('quantity'));

        // Inventory rows are deleted with the account.
        app(AccountDeletionService::class)->deleteUser($user);
        $this->assertSame(0, InventoryItem::where('city_id', $city->id)->count());
    }
}
