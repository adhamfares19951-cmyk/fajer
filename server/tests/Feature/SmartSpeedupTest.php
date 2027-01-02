<?php

namespace Tests\Feature;

use App\Models\City;
use App\Models\InventoryItem;
use App\Models\Kingdom;
use App\Models\TimedAction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 3 / stage 5: one tap picks the speedup that wastes least, previews it, then spends it. */
class SmartSpeedupTest extends TestCase
{
    use RefreshDatabase;

    private function player(string $email = 'smart@andalus.test'): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'أمير '.substr(md5($email), 0, 6),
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

    private function timer(City $city, int $minutesLeft, string $type = 'building'): TimedAction
    {
        return TimedAction::create([
            'city_id' => $city->id,
            'type' => $type,
            'payload' => ['building_type' => 'palace', 'plot' => 0, 'to_level' => 2],
            'started_at' => now(),
            'finishes_at' => now()->addMinutes($minutesLeft),
            'status' => TimedAction::STATUS_PENDING,
        ]);
    }

    public function test_preview_picks_the_largest_speedup_that_wastes_nothing_and_spends_nothing(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-26 12:00:00'));

        try {
            [, $city] = $this->player();
            InventoryItem::create(['city_id' => $city->id, 'item_key' => 'speedup_5m', 'quantity' => 4]);
            InventoryItem::create(['city_id' => $city->id, 'item_key' => 'speedup_15m', 'quantity' => 2]);
            InventoryItem::create(['city_id' => $city->id, 'item_key' => 'speedup_60m', 'quantity' => 1]);
            $action = $this->timer($city, 40);

            $res = $this->postJson("/api/v1/city/actions/{$action->id}/smart-speedup/preview")->assertOk();

            // 60m would overshoot 40m by 20m, more than the smallest speedup owned (5m), so 15m wins.
            $res->assertJsonPath('preview.item_key', 'speedup_15m')
                ->assertJsonPath('preview.minutes', 15)
                ->assertJsonPath('preview.remaining_after_seconds', 25 * 60)
                ->assertJsonPath('preview.waste_seconds', 0)
                ->assertJsonPath('preview.quantity_before', 2)
                ->assertJsonPath('preview.quantity_after', 1)
                ->assertJsonPath('preview.needs_confirm', true);

            // A preview never spends.
            $this->assertSame(2, (int) InventoryItem::where('city_id', $city->id)->where('item_key', 'speedup_15m')->value('quantity'));
            $this->assertSame('2026-12-26 12:40:00', $action->fresh()->finishes_at->format('Y-m-d H:i:s'));
        } finally {
            Carbon::setTestNow();
        }
    }

    public function test_confirm_spends_exactly_one_and_shortens_the_timer(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-26 12:00:00'));

        try {
            [, $city] = $this->player('smart-confirm@andalus.test');
            InventoryItem::create(['city_id' => $city->id, 'item_key' => 'speedup_15m', 'quantity' => 2]);
            $action = $this->timer($city, 40);

            $this->postJson("/api/v1/city/actions/{$action->id}/smart-speedup")
                ->assertOk()
                ->assertJsonPath('spent.item_key', 'speedup_15m')
                ->assertJsonPath('spent.quantity_after', 1);

            $this->assertSame('2026-12-26 12:25:00', $action->fresh()->finishes_at->format('Y-m-d H:i:s'));
            $this->assertSame(1, (int) InventoryItem::where('city_id', $city->id)->where('item_key', 'speedup_15m')->value('quantity'));
        } finally {
            Carbon::setTestNow();
        }
    }

    public function test_an_empty_bag_says_so_instead_of_spending_gold(): void
    {
        [, $city] = $this->player('smart-empty@andalus.test');
        $action = $this->timer($city, 30);

        $this->postJson("/api/v1/city/actions/{$action->id}/smart-speedup/preview")
            ->assertOk()
            ->assertJsonPath('preview.item_key', null)
            ->assertJsonPath('preview.reason', 'no_speedup');

        $this->postJson("/api/v1/city/actions/{$action->id}/smart-speedup")
            ->assertOk()
            ->assertJsonPath('spent.item_key', null)
            ->assertJsonPath('spent.reason', 'no_speedup');
    }

    public function test_a_speedup_never_overshoots_by_more_than_the_smallest_one_owned(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-26 12:00:00'));

        try {
            [, $city] = $this->player('smart-small@andalus.test');
            InventoryItem::create(['city_id' => $city->id, 'item_key' => 'speedup_60m', 'quantity' => 1]);
            $action = $this->timer($city, 50);

            // Only one speedup in the bag, so it is the smallest one and may overshoot by up to itself.
            $this->postJson("/api/v1/city/actions/{$action->id}/smart-speedup/preview")
                ->assertOk()
                ->assertJsonPath('preview.item_key', 'speedup_60m')
                ->assertJsonPath('preview.remaining_after_seconds', 0)
                ->assertJsonPath('preview.waste_seconds', 10 * 60);
        } finally {
            Carbon::setTestNow();
        }
    }

    public function test_a_finished_timer_cannot_be_smart_sped(): void
    {
        [, $city] = $this->player('smart-done@andalus.test');
        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'speedup_15m', 'quantity' => 1]);
        $action = $this->timer($city, -5);

        $this->postJson("/api/v1/city/actions/{$action->id}/smart-speedup")
            ->assertStatus(422)
            ->assertJsonPath('code', 'action_done');
    }

    public function test_another_players_timer_is_not_found(): void
    {
        [, $city] = $this->player('smart-mine@andalus.test');
        [, $other] = $this->player('smart-theirs@andalus.test');
        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'speedup_15m', 'quantity' => 1]);
        $action = $this->timer($other, 30);

        Sanctum::actingAs(User::where('email', 'smart-mine@andalus.test')->firstOrFail());

        $this->postJson("/api/v1/city/actions/{$action->id}/smart-speedup/preview")->assertNotFound();
        $this->postJson("/api/v1/city/actions/{$action->id}/smart-speedup")->assertNotFound();
    }
}
