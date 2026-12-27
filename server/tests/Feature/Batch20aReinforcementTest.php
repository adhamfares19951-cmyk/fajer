<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Domain\BattleSimulator;
use App\Game\Services\AccountDeletionService;
use App\Game\Services\AllianceService;
use App\Game\Services\EmirService;
use App\Game\Services\MarchService;
use App\Game\Services\ResourceService;
use App\Game\Services\TroopService;
use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\BattleReport;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\DailyState;
use App\Models\Kingdom;
use App\Models\Mail;
use App\Models\MapTile;
use App\Models\March;
use App\Models\PlayerHero;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Batch20aReinforcementTest extends TestCase
{
    use RefreshDatabase;

    private int $nextX = 200;

    private function createPlayer(string $email, int $infantry = 300, int $embassyLevel = 0, int $hospitalLevel = 5): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba-1',
            'name' => 'قرطبة 1',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => explode('@', $email)[0],
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        $city = $user->currentCity();

        // Give each city deterministic nearby coordinates & remove newbie shield for PvP tests.
        $x = $this->nextX;
        $this->nextX += 2;
        $city->x = $x;
        $city->y = 200;
        $city->shield_until = null;
        $city->newbie_shield = false;
        $city->palace_level = 6;
        $city->save();

        MapTile::query()
            ->where('kingdom_id', $city->kingdom_id)
            ->where('x', $x)
            ->where('y', 200)
            ->where(fn ($q) => $q->whereNull('owner_city_id')->orWhere('owner_city_id', '!=', $city->id))
            ->delete();
        MapTile::query()->where('owner_city_id', $city->id)->update(['x' => $x, 'y' => 200]);

        Building::updateOrCreate(
            ['city_id' => $city->id, 'type' => 'palace'],
            ['plot' => 0, 'level' => 6],
        );

        if ($embassyLevel > 0) {
            Building::updateOrCreate(
                ['city_id' => $city->id, 'type' => 'embassy'],
                ['plot' => 0, 'level' => $embassyLevel],
            );
        }

        if ($hospitalLevel > 0) {
            Building::updateOrCreate(
                ['city_id' => $city->id, 'type' => 'hospital'],
                ['plot' => 0, 'level' => $hospitalLevel],
            );
        }

        Troop::updateOrCreate(
            ['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1],
            ['count' => $infantry, 'wounded' => 0],
        );

        CityResource::query()->where('city_id', $city->id)->update(['amount' => 50000]);
        app(EmirService::class)->syncCityPower($city);
        app(ResourceService::class)->recalculate($city);

        return [$user, $city->fresh()];
    }

    private function createAllianceWith(City $leader, array $members = []): Alliance
    {
        $tag = strtoupper(substr(md5((string) $leader->id.uniqid()), 0, 3));
        $alliance = Alliance::create([
            'kingdom_id' => $leader->kingdom_id,
            'leader_city_id' => $leader->id,
            'name' => "حلف {$tag}",
            'tag' => $tag,
            'emblem' => 'crescent',
            'join_mode' => Alliance::JOIN_OPEN,
            'power' => $leader->power,
        ]);

        AllianceMember::create([
            'alliance_id' => $alliance->id,
            'city_id' => $leader->id,
            'rank' => AllianceMember::RANK_R5,
            'last_active_at' => now(),
            'joined_at' => now(),
        ]);

        foreach ($members as $m) {
            AllianceMember::create([
                'alliance_id' => $alliance->id,
                'city_id' => $m->id,
                'rank' => AllianceMember::RANK_R1,
                'last_active_at' => now(),
                'joined_at' => now(),
            ]);
        }

        return $alliance;
    }

    public function test_item1_reinforce_rejects_hero_and_siege(): void
    {
        [$uHost, $host] = $this->createPlayer('host1@andalus.test', 100, embassyLevel: 2);
        [$uAlly, $ally] = $this->createPlayer('ally1@andalus.test', 200);
        $this->createAllianceWith($host, [$ally]);

        Troop::updateOrCreate(['city_id' => $ally->id, 'type' => 'siege', 'tier' => 1], ['count' => 20, 'wounded' => 0]);
        $hero = PlayerHero::create([
            'city_id' => $ally->id,
            'hero_key' => 'tariq_ibn_ziyad',
            'recruited' => true,
            'level' => 5,
            'stars' => 1,
            'shards' => 0,
        ]);

        Sanctum::actingAs($uAlly);

        $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
            'hero_id' => $hero->id,
        ])->assertStatus(422)->assertJsonPath('code', 'reinforce_no_hero');

        $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'siege', 'tier' => 1, 'count' => 10]],
        ])->assertStatus(422)->assertJsonPath('code', 'reinforce_no_siege');
    }

    public function test_item2_embassy_capacity_includes_incoming_and_blocks_without_embassy_or_non_ally(): void
    {
        [, $noEmbassyHost] = $this->createPlayer('noemb@andalus.test', 1000, embassyLevel: 0);
        [, $host] = $this->createPlayer('host2@andalus.test', 1000, embassyLevel: 1); // 1 * 2,000 = 2,000
        [$uAlly1, $ally1] = $this->createPlayer('ally2a@andalus.test', 3000);
        [$uAlly2, $ally2] = $this->createPlayer('ally2b@andalus.test', 3000);
        [$uOutsider, $outsider] = $this->createPlayer('out2@andalus.test', 3000);

        $this->createAllianceWith($host, [$noEmbassyHost, $ally1, $ally2]);

        // Outsider cannot reinforce.
        Sanctum::actingAs($uOutsider);
        $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 500]],
        ])->assertStatus(422)->assertJsonPath('code', 'not_same_alliance');

        // Target without Embassy cannot receive.
        Sanctum::actingAs($uAlly1);
        $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $noEmbassyHost->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 500]],
        ])->assertStatus(422)->assertJsonPath('code', 'no_embassy');

        // Ally 1 sends 1,500 (marching) -> ok (1,500 / 2,000).
        $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 1500]],
        ])->assertOk();

        // Ally 2 tries to send 600 while Ally 1's 1,500 is still marching -> 1,500 + 600 = 2,100 > 2,000 -> rejected!
        Sanctum::actingAs($uAlly2);
        $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 600]],
        ])->assertStatus(422)->assertJsonPath('code', 'reinforce_capacity_exceeded');

        // Ally 2 sends 500 -> exact fit 1,500 + 500 = 2,000 -> ok!
        $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 500]],
        ])->assertOk();

        $this->assertSame(2000, app(MarchService::class)->reinforcementUsedCapacity($host));
    }

    public function test_item3_arrival_rechecks_alliance_and_capacity_and_returns_intact_on_failure(): void
    {
        [, $host] = $this->createPlayer('host3@andalus.test', 100, embassyLevel: 1);
        [$uAlly, $ally] = $this->createPlayer('ally3@andalus.test', 200);
        $this->createAllianceWith($host, [$ally]);

        Sanctum::actingAs($uAlly);
        $res = $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();

        $marchId = $res->json('march.id');

        // Simulate ally losing alliance membership before arrival (without running leave's return sweep).
        AllianceMember::query()->where('city_id', $ally->id)->delete();

        $march = March::findOrFail($marchId);
        Carbon::setTestNow($march->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally);

        $march->refresh();
        $this->assertSame(March::STATUS_RETURNING, $march->status);
        $this->assertNotNull($march->returns_at);

        // Return completes -> all 100 troops back intact.
        Carbon::setTestNow($march->returns_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally);

        $this->assertSame(200, (int) Troop::where('city_id', $ally->id)->where('type', 'infantry')->value('count'));
        Carbon::setTestNow();
    }

    public function test_item4_5_6_garrisoned_uses_slot_keeps_upkeep_and_power_and_awards_no_map_march_progress(): void
    {
        [, $host] = $this->createPlayer('host456@andalus.test', 100, embassyLevel: 2);
        [$uAlly, $ally] = $this->createPlayer('ally456@andalus.test', 200);
        $this->createAllianceWith($host, [$ally]);

        // Restrict palace to level 1 -> max 1 march slot.
        $ally->palace_level = 1;
        $ally->save();
        Building::where('city_id', $ally->id)->where('type', 'palace')->update(['level' => 1]);
        app(EmirService::class)->syncCityPower($ally);
        app(ResourceService::class)->recalculate($ally);

        $troopService = app(TroopService::class);
        $initialUpkeep = $troopService->upkeepPerHour($ally);
        $initialPower = (int) $ally->fresh()->power;

        Sanctum::actingAs($uAlly);
        $res = $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 120]],
        ])->assertOk();
        $march = March::findOrFail($res->json('march.id'));

        // Arrive & garrison.
        Carbon::setTestNow($march->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally);
        $march->refresh();
        $this->assertSame(March::STATUS_GARRISONED, $march->status);

        // Item 4: CityResource includes garrisoned march & slot is still occupied.
        $cityRes = $this->getJson('/api/v1/city')->assertOk();
        $this->assertCount(1, $cityRes->json('marches'));
        $this->assertSame(March::STATUS_GARRISONED, $cityRes->json('marches.0.status'));
        $this->assertTrue((bool) $cityRes->json('marches.0.can_withdraw'));

        $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 10]],
        ])->assertStatus(422)->assertJsonPath('code', 'march_slots_full');

        // Item 5: Sender still pays full wheat upkeep & keeps full troop power while garrisoned.
        $this->assertEqualsWithDelta($initialUpkeep, $troopService->upkeepPerHour($ally->fresh()), 0.001);
        $this->assertSame($initialPower, (int) $ally->fresh()->power);

        // Item 6: No map_march daily progress or race points recorded.
        $daily = DailyState::query()->where('city_id', $ally->id)->first();
        $this->assertSame(0, (int) ($daily?->progress['map_march'] ?? 0));
        $this->assertSame(0, (int) ($daily?->race_points ?? 0));

        // Withdraw & return -> no double counting of power or upkeep.
        $wRes = $this->postJson("/api/v1/alliance/reinforcements/{$march->id}/withdraw")->assertOk();
        $returnsAt = Carbon::parse($wRes->json('march.returns_at'));
        Carbon::setTestNow($returnsAt->copy()->addSecond());
        app(MarchService::class)->finishDue($ally);

        $this->assertEqualsWithDelta($initialUpkeep, $troopService->upkeepPerHour($ally->fresh()), 0.001);
        $this->assertSame($initialPower, (int) $ally->fresh()->power);
        Carbon::setTestNow();
    }

    public function test_item7_8_9_10_11_13_reinforcement_defends_before_pvp_even_if_unprocessed_and_reports_work(): void
    {
        [$uHost, $host] = $this->createPlayer('host7@andalus.test', 150, embassyLevel: 2, hospitalLevel: 5);
        [$uAlly, $ally] = $this->createPlayer('ally7@andalus.test', 250, embassyLevel: 1, hospitalLevel: 5);
        [$uAtk, $attacker] = $this->createPlayer('atk7@andalus.test', 280, embassyLevel: 0, hospitalLevel: 5);
        $this->createAllianceWith($host, [$ally]);

        // Ally sends 200 infantry arriving at T+30s.
        Sanctum::actingAs($uAlly);
        $reinfRes = $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk();
        $reinfMarch = March::findOrFail($reinfRes->json('march.id'));

        // Attacker dispatches attack arriving AFTER reinforcement.
        Sanctum::actingAs($uAtk);
        $atkRes = $this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 260]],
        ])->assertOk();
        $atkMarch = March::findOrFail($atkRes->json('march.id'));

        // Force reinforcement arrives_at <= attack arrives_at, and DO NOT run finishDue on ally or host!
        $reinfMarch->arrives_at = $atkMarch->arrives_at->copy()->subSeconds(2);
        $reinfMarch->save();

        // Advance time past attack arrival and run finishDue ONLY on attacker (Item 7).
        Carbon::setTestNow($atkMarch->arrives_at->copy()->addSecond());
        $marchService = app(MarchService::class);
        $marchService->setBattleSeed(424242);
        $marchService->finishDue($attacker);
        $marchService->setBattleSeed(null);

        $reinfMarch->refresh();
        $report = BattleReport::query()->latest('id')->firstOrFail();

        // Combined defender initial_total = 150 (host) + 200 (ally) = 350!
        $this->assertSame(350, (int) $report->result['defender']['initial_total']);

        // Conservation check for host city: before = remaining + wounded + dead.
        $hostTroop = Troop::where('city_id', $host->id)->where('type', 'infantry')->where('tier', 1)->firstOrFail();
        $hostRem = (int) $hostTroop->count;
        $hostWounded = (int) $hostTroop->wounded;

        // Item 13: Ally received battle report mail with outcome and own losses.
        $allyMail = Mail::query()->where('city_id', $ally->id)->where('category', Mail::CATEGORY_BATTLE)->latest('id')->first();
        $this->assertNotNull($allyMail);
        $allyInfo = $allyMail->data['ally_reinforcement'] ?? null;
        $this->assertNotNull($allyInfo);
        $this->assertSame($host->id, $allyInfo['reinforced_city_id']);
        $this->assertSame(200, (int) $allyInfo['initial_total']);
        $this->assertSame(
            200,
            (int) $allyInfo['remaining_total'] + (int) $allyInfo['wounded_total'] + (int) $allyInfo['dead_total'],
        );

        // Conservation check across host + ally combined.
        $hostDead = 150 - $hostRem - $hostWounded;
        $this->assertGreaterThanOrEqual(0, $hostDead);
        $this->assertSame(150, $hostRem + $hostWounded + $hostDead);

        // Item 13: Scout report shows total garrisoned reinforcement troops.
        $hostTile = MapTile::where('owner_city_id', $host->id)->firstOrFail();
        City::where('id', $host->id)->update(['shield_until' => null]);
        $host->refresh();
        Sanctum::actingAs($uAtk);
        $scoutRes = $this->postJson('/api/v1/map/scout', ['tile_id' => $hostTile->id])->assertOk();
        $this->assertSame((int) $allyInfo['remaining_total'], (int) $scoutRes->json('scout.reinforcement_troops'));

        // Item 11: When ally withdraws, wounded return to ally's hospital.
        if ($reinfMarch->status === March::STATUS_GARRISONED) {
            Sanctum::actingAs($uAlly);
            $wRes = $this->postJson("/api/v1/alliance/reinforcements/{$reinfMarch->id}/withdraw")->assertOk();
            $returnsAt = Carbon::parse($wRes->json('march.returns_at'));
            Carbon::setTestNow($returnsAt->copy()->addSecond());
            $marchService->finishDue($ally);
        } elseif ($reinfMarch->status === March::STATUS_RETURNING) {
            Carbon::setTestNow($reinfMarch->returns_at->copy()->addSecond());
            $marchService->finishDue($ally);
        }

        $allyTroop = Troop::where('city_id', $ally->id)->where('type', 'infantry')->where('tier', 1)->firstOrFail();
        $this->assertSame((int) $allyInfo['wounded_total'], (int) $allyTroop->wounded);
        $this->assertSame(50 + (int) $allyInfo['remaining_total'], (int) $allyTroop->count);

        Carbon::setTestNow();
    }

    public function test_item8_non_alliance_garrison_is_excluded_from_battle(): void
    {
        [, $host] = $this->createPlayer('host8@andalus.test', 100, embassyLevel: 2);
        [$uAlly, $ally] = $this->createPlayer('ally8@andalus.test', 200);
        [$uAtk, $attacker] = $this->createPlayer('atk8@andalus.test', 120);
        $this->createAllianceWith($host, [$ally]);

        Sanctum::actingAs($uAlly);
        $reinfRes = $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 150]],
        ])->assertOk();
        $reinfMarch = March::findOrFail($reinfRes->json('march.id'));

        Carbon::setTestNow($reinfMarch->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally);
        $this->assertSame(March::STATUS_GARRISONED, $reinfMarch->fresh()->status);

        // Simulate window between leave transaction and return transaction: remove membership row directly.
        AllianceMember::query()->where('city_id', $ally->id)->delete();

        Sanctum::actingAs($uAtk);
        $atkRes = $this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();
        $atkMarch = March::findOrFail($atkRes->json('march.id'));

        Carbon::setTestNow($atkMarch->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($attacker);

        $report = BattleReport::query()->latest('id')->firstOrFail();
        // Only host's 100 troops fought — ex-ally's 150 did NOT participate.
        $this->assertSame(100, (int) $report->result['defender']['initial_total']);
        Carbon::setTestNow();
    }

    public function test_ally_with_full_hospital_splits_excess_by_config_defender_excess_dead(): void
    {
        // Host has huge hospital (level 10 -> lots of free beds), Ally has FULL hospital (0 free beds).
        [, $host] = $this->createPlayer('hostfull@andalus.test', 100, embassyLevel: 2, hospitalLevel: 10);
        [$uAlly, $ally] = $this->createPlayer('allyfull@andalus.test', 200, embassyLevel: 1, hospitalLevel: 1);
        [$uAtk, $attacker] = $this->createPlayer('atkfull@andalus.test', 400, embassyLevel: 0, hospitalLevel: 5);
        $this->createAllianceWith($host, [$ally]);

        // Fill ally's hospital completely so freeHospitalBeds($ally) === 0.
        $allyCap = app(TroopService::class)->hospitalCapacity($ally);
        Troop::where('city_id', $ally->id)->where('type', 'infantry')->update(['wounded' => $allyCap]);
        $this->assertSame(0, app(TroopService::class)->freeHospitalBeds($ally));

        Sanctum::actingAs($uAlly);
        $reinfRes = $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 150]],
        ])->assertOk();
        $reinfMarch = March::findOrFail($reinfRes->json('march.id'));

        Carbon::setTestNow($reinfMarch->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally);

        Sanctum::actingAs($uAtk);
        $atkRes = $this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 350]],
        ])->assertOk();
        $atkMarch = March::findOrFail($atkRes->json('march.id'));

        Carbon::setTestNow($atkMarch->arrives_at->copy()->addSecond());
        $marchService = app(MarchService::class);
        $marchService->setBattleSeed(12345);
        $marchService->finishDue($attacker);
        $marchService->setBattleSeed(null);

        $allyMail = Mail::query()->where('city_id', $ally->id)->where('category', Mail::CATEGORY_BATTLE)->latest('id')->firstOrFail();
        $allyInfo = $allyMail->data['ally_reinforcement'];

        // Ally had 0 free hospital beds -> 0 new wounded, some died, and exact conservation holds.
        $this->assertSame(0, (int) $allyInfo['wounded_total']);
        $this->assertGreaterThan(0, (int) $allyInfo['dead_total']);
        $this->assertGreaterThan(0, (int) $allyInfo['remaining_total']);
        $this->assertSame(
            150,
            (int) $allyInfo['remaining_total'] + (int) $allyInfo['wounded_total'] + (int) $allyInfo['dead_total'],
        );

        // Half of excess saved + report totals reflect post-split results (not raw simulator output).
        $report = BattleReport::query()->latest('id')->firstOrFail();
        $hostTroop = Troop::where('city_id', $host->id)->where('type', 'infantry')->where('tier', 1)->firstOrFail();
        $hostRem = (int) $hostTroop->count;
        $hostWounded = (int) $hostTroop->wounded;
        $hostDead = 100 - $hostRem - $hostWounded;

        $this->assertSame(0, $hostDead);
        $this->assertSame($hostRem + (int) $allyInfo['remaining_total'], (int) $report->result['defender']['remaining_total']);
        $this->assertSame($hostWounded + (int) $allyInfo['wounded_total'], (int) $report->result['defender']['wounded_total']);
        $this->assertSame((int) $allyInfo['dead_total'], (int) $report->result['defender']['dead_total']);
        $this->assertGreaterThan((int) floor((int) $report->result['defender']['remaining_total'] * 0.60), (int) $allyInfo['remaining_total']);

        Carbon::setTestNow();
    }

    public function test_two_consecutive_battles_never_exceed_ally_hospital_capacity(): void
    {
        [, $host] = $this->createPlayer('host2b@andalus.test', 50, embassyLevel: 3, hospitalLevel: 10);
        [$uAlly, $ally] = $this->createPlayer('ally2b@andalus.test', 400, embassyLevel: 1, hospitalLevel: 1);
        [$uAtk, $attacker] = $this->createPlayer('atk2b@andalus.test', 600, embassyLevel: 0, hospitalLevel: 5);
        $this->createAllianceWith($host, [$ally]);

        // Leave ally with exactly 30 free hospital beds.
        $allyCap = app(TroopService::class)->hospitalCapacity($ally);
        Troop::where('city_id', $ally->id)->where('type', 'infantry')->update(['wounded' => max(0, $allyCap - 30)]);
        $this->assertSame(30, app(TroopService::class)->freeHospitalBeds($ally));

        Sanctum::actingAs($uAlly);
        $reinfRes = $this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 350]],
        ])->assertOk();
        $reinfMarch = March::findOrFail($reinfRes->json('march.id'));

        Carbon::setTestNow($reinfMarch->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally);

        // Battle 1.
        Sanctum::actingAs($uAtk);
        $atk1 = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 150]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($atk1->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($attacker);

        // Clear any auto-shield on host and send Battle 2 against the SAME garrisoned reinforcement.
        City::where('id', $host->id)->update(['shield_until' => null]);
        $host->refresh();

        $atk2 = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 150]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($atk2->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($attacker);

        // Total wounded across ally's city + garrisoned march MUST NOT exceed ally's hospital capacity!
        $inCityWounded = (int) Troop::where('city_id', $ally->id)->sum('wounded');
        $reinfMarch->refresh();
        $onMarchWounded = array_sum(array_map(fn ($s) => (int) ($s['wounded'] ?? 0), $reinfMarch->troops ?? []));

        $this->assertLessThanOrEqual($allyCap, $inCityWounded + $onMarchWounded);
        Carbon::setTestNow();
    }

    public function test_item12_zero_healthy_reinforcement_auto_returns_with_wounded_or_closes(): void
    {
        [, $host] = $this->createPlayer('host12@andalus.test', 0, embassyLevel: 2, hospitalLevel: 1);
        [$uAlly, $ally] = $this->createPlayer('ally12@andalus.test', 0, embassyLevel: 1, hospitalLevel: 5);
        [$uAtk, $attacker] = $this->createPlayer('atk12@andalus.test', 0, embassyLevel: 0, hospitalLevel: 5);
        $this->createAllianceWith($host, [$ally]);

        // 1 T1 archer vs 1,000,000 T1 cavalry (balanced) guarantees 0 healthy remaining even with frontage_exponent=0.10.
        config(['game.map.march.march_cap_base' => 2000000]);
        Troop::updateOrCreate(['city_id' => $ally->id, 'type' => 'archer', 'tier' => 1], ['count' => 10, 'wounded' => 0]);
        Troop::updateOrCreate(['city_id' => $attacker->id, 'type' => 'cavalry', 'tier' => 1], ['count' => 1000000, 'wounded' => 0]);
        CityResource::query()->where('city_id', $attacker->id)->update(['amount' => 5000000]);

        Sanctum::actingAs($uAlly);
        $reinfMarch = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'archer', 'tier' => 1, 'count' => 1]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($reinfMarch->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally);

        Sanctum::actingAs($uAtk);
        $atkMarch = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'formation' => 'balanced',
            'troops' => [['type' => 'cavalry', 'tier' => 1, 'count' => 1000000]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($atkMarch->arrives_at->copy()->addSecond());
        $marchService = app(MarchService::class);
        $marchService->setBattleSeed(10101);
        $marchService->finishDue($attacker);

        $reinfMarch->refresh();
        // Ally had plenty of hospital beds -> 1 wounded, 0 healthy -> auto-returns with wounded!
        $this->assertSame(0, array_sum(array_map(fn ($s) => (int) ($s['count'] ?? 0), $reinfMarch->troops ?? [])));
        $this->assertSame(1, array_sum(array_map(fn ($s) => (int) ($s['wounded'] ?? 0), $reinfMarch->troops ?? [])));
        $this->assertSame(March::STATUS_RETURNING, $reinfMarch->status);
        $this->assertNotNull($reinfMarch->returns_at);

        // Return attacker's march before sending the second attack (palace lv6 allows multiple slots, but troops must be back).
        Carbon::setTestNow($atkMarch->fresh()->returns_at->copy()->addSecond());
        $marchService->finishDue($attacker);

        // Test closure (STATUS_DONE) when 0 healthy and 0 wounded remain (0 beds + 100% excess dead config).
        config(['game.battle.loss_rules.pvp.defender_excess_dead' => 1.0]);
        City::where('id', $host->id)->update(['shield_until' => null]);
        $host->refresh();
        $allyCap = app(TroopService::class)->hospitalCapacity($ally);
        Troop::where('city_id', $ally->id)->where('type', 'archer')->where('tier', 1)->update(['count' => 10, 'wounded' => $allyCap]);

        Sanctum::actingAs($uAlly);
        $reinf2 = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'archer', 'tier' => 1, 'count' => 1]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($reinf2->arrives_at->copy()->addSecond());
        $marchService->finishDue($ally);

        Sanctum::actingAs($uAtk);
        $atk2 = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'formation' => 'balanced',
            'troops' => [['type' => 'cavalry', 'tier' => 1, 'count' => 900000]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($atk2->arrives_at->copy()->addSecond());
        $marchService->finishDue($attacker);
        $marchService->setBattleSeed(null);

        $this->assertSame(March::STATUS_DONE, $reinf2->fresh()->status);
        Carbon::setTestNow();
    }

    public function test_item9_only_defender_buffs_apply_not_ally_buffs(): void
    {
        [, $host] = $this->createPlayer('host9@andalus.test', 100, embassyLevel: 2, hospitalLevel: 5);
        [$uAlly, $ally] = $this->createPlayer('ally9@andalus.test', 200, embassyLevel: 1, hospitalLevel: 5);
        [$uAtk, $attacker] = $this->createPlayer('atk9@andalus.test', 200, embassyLevel: 0, hospitalLevel: 5);
        $this->createAllianceWith($host, [$ally]);

        // Give ally maxed infantry defense research — must NOT affect the battle at host's city.
        \App\Models\Research::updateOrCreate(
            ['city_id' => $ally->id, 'tech_key' => 'iron_shields'],
            ['level' => 5],
        );

        Sanctum::actingAs($uAlly);
        $reinf = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($reinf->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally);

        $seed = 777111;
        $expected = BattleSimulator::run(
            [
                'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
                'formation' => 'balanced',
                'bonuses' => app(\App\Game\Services\BonusResolver::class)->all($attacker),
                'hungry' => (bool) $attacker->hungry,
                'hospital_free' => app(TroopService::class)->freeHospitalBeds($attacker),
            ],
            [
                'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
                'formation' => 'shield_wall',
                'bonuses' => app(\App\Game\Services\BonusResolver::class)->all($host),
                'hungry' => (bool) $host->hungry,
                'hospital_free' => PHP_INT_MAX,
                'wall_bonus' => 0.0,
            ],
            GameConfig::battleConfig(),
            mode: 'pvp',
            seed: $seed,
        );

        Sanctum::actingAs($uAtk);
        $atkMarch = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($atkMarch->arrives_at->copy()->addSecond());
        $marchService = app(MarchService::class);
        $marchService->setBattleSeed($seed);
        $marchService->finishDue($attacker);
        $marchService->setBattleSeed(null);

        $report = BattleReport::query()->latest('id')->firstOrFail();
        $this->assertSame($expected['winner'], $report->winner);
        $this->assertSame($expected['defender']['remaining_total'], $report->result['defender']['remaining_total']);
        $this->assertSame($expected['attacker']['remaining_total'], $report->result['attacker']['remaining_total']);
        Carbon::setTestNow();
    }

    public function test_item14_withdraw_and_send_back_use_full_duration_and_are_idempotent(): void
    {
        [$uHost, $host] = $this->createPlayer('host14@andalus.test', 100, embassyLevel: 2);
        [$uAlly1, $ally1] = $this->createPlayer('ally14a@andalus.test', 200);
        [$uAlly2, $ally2] = $this->createPlayer('ally14b@andalus.test', 200);
        $this->createAllianceWith($host, [$ally1, $ally2]);

        Sanctum::actingAs($uAlly1);
        $m1 = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
        ])->assertOk()->json('march.id'));

        Sanctum::actingAs($uAlly2);
        $m2 = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
        ])->assertOk()->json('march.id'));

        $fullTravel1 = (int) $m1->departs_at->diffInSeconds($m1->arrives_at);
        $fullTravel2 = (int) $m2->departs_at->diffInSeconds($m2->arrives_at);

        Carbon::setTestNow($m2->arrives_at->copy()->addSeconds(10));
        app(MarchService::class)->finishDue($host);

        // Withdraw by sender (ally1): full duration + idempotent on 2nd call.
        Sanctum::actingAs($uAlly1);
        $withdrawNow = now()->copy();
        $r1 = $this->postJson("/api/v1/alliance/reinforcements/{$m1->id}/withdraw")->assertOk();
        $returnsAt1 = Carbon::parse($r1->json('march.returns_at'));
        $this->assertEqualsWithDelta($fullTravel1, $withdrawNow->diffInSeconds($returnsAt1), 1);

        Carbon::setTestNow($withdrawNow->copy()->addSeconds(5));
        $r1Again = $this->postJson("/api/v1/alliance/reinforcements/{$m1->id}/withdraw")->assertOk();
        $this->assertSame($r1->json('march.returns_at'), $r1Again->json('march.returns_at'));

        // Send-back by host (ally2): full duration + idempotent on 2nd call.
        Sanctum::actingAs($uHost);
        $sendBackNow = now()->copy();
        $r2 = $this->postJson("/api/v1/alliance/reinforcements/{$m2->id}/send-back")->assertOk();
        $returnsAt2 = Carbon::parse($r2->json('march.returns_at'));
        $this->assertEqualsWithDelta($fullTravel2, $sendBackNow->diffInSeconds($returnsAt2), 1);

        Carbon::setTestNow($sendBackNow->copy()->addSeconds(5));
        $r2Again = $this->postJson("/api/v1/alliance/reinforcements/{$m2->id}/send-back")->assertOk();
        $this->assertSame($r2->json('march.returns_at'), $r2Again->json('march.returns_at'));

        Carbon::setTestNow();
    }

    public function test_item15_leave_and_kick_return_reinforcements_in_both_directions(): void
    {
        [$uLeader, $leader] = $this->createPlayer('lead15@andalus.test', 200, embassyLevel: 2);
        [$uMem1, $mem1] = $this->createPlayer('mem15a@andalus.test', 200, embassyLevel: 2);
        [$uMem2, $mem2] = $this->createPlayer('mem15b@andalus.test', 200, embassyLevel: 2);
        $this->createAllianceWith($leader, [$mem1, $mem2]);

        // mem1 reinforces leader, AND leader reinforces mem1 (both directions!).
        Sanctum::actingAs($uMem1);
        $mOut = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $leader->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
        ])->assertOk()->json('march.id'));

        Sanctum::actingAs($uLeader);
        $mIn = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $mem1->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
        ])->assertOk()->json('march.id'));

        // mem2 reinforces leader.
        Sanctum::actingAs($uMem2);
        $mMem2 = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $leader->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($mMem2->arrives_at->copy()->addSeconds(5));
        app(MarchService::class)->finishAllDue();

        // mem1 leaves -> BOTH mOut and mIn flip to returning.
        app(AllianceService::class)->leave($mem1);
        $this->assertSame(March::STATUS_RETURNING, $mOut->fresh()->status);
        $this->assertSame(March::STATUS_RETURNING, $mIn->fresh()->status);

        // leader kicks mem2 -> mMem2 flips to returning.
        $mem2Row = AllianceMember::where('city_id', $mem2->id)->firstOrFail();
        app(AllianceService::class)->kick($leader, $mem2Row);
        $this->assertSame(March::STATUS_RETURNING, $mMem2->fresh()->status);

        Carbon::setTestNow();
    }

    public function test_item16_host_account_deletion_returns_ally_troops_and_sender_deletion_frees_capacity(): void
    {
        [$uHost, $host] = $this->createPlayer('host16@andalus.test', 100, embassyLevel: 2);
        [$uAlly1, $ally1] = $this->createPlayer('ally16a@andalus.test', 200);
        [$uAlly2, $ally2] = $this->createPlayer('ally16b@andalus.test', 200);
        $this->createAllianceWith($host, [$ally1, $ally2]);

        Sanctum::actingAs($uAlly1);
        $m1 = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk()->json('march.id'));

        Sanctum::actingAs($uAlly2);
        $m2 = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($m2->arrives_at->copy()->addSeconds(5));
        app(MarchService::class)->finishAllDue();
        $this->assertSame(200, app(MarchService::class)->reinforcementUsedCapacity($host));

        // Extra test: Deleting SENDER (ally2) removes their garrison and frees host's Embassy capacity immediately.
        app(AccountDeletionService::class)->deleteUser($uAlly2);
        $this->assertNull(March::find($m2->id));
        $this->assertSame(100, app(MarchService::class)->reinforcementUsedCapacity($host));

        // Item 16: Deleting HOST returns ally1's troops safely even though target_city_id becomes null.
        app(AccountDeletionService::class)->deleteUser($uHost);
        $m1->refresh();
        $this->assertSame(March::STATUS_RETURNING, $m1->status);
        $this->assertNull($m1->target_city_id);
        $this->assertNotNull($m1->returns_at);

        Carbon::setTestNow($m1->returns_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally1);

        $this->assertSame(March::STATUS_DONE, $m1->fresh()->status);
        $this->assertSame(200, (int) Troop::where('city_id', $ally1->id)->where('type', 'infantry')->value('count'));
        Carbon::setTestNow();
    }

    public function test_battle_without_reinforcement_matches_direct_simulator_with_same_seed(): void
    {
        [, $def] = $this->createPlayer('defseed@andalus.test', 180, embassyLevel: 0, hospitalLevel: 5);
        [$uAtk, $atk] = $this->createPlayer('atkseed@andalus.test', 200, embassyLevel: 0, hospitalLevel: 5);

        $seed = 987654;
        $battleCfg = GameConfig::battleConfig();
        $expected = BattleSimulator::run(
            [
                'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 150]],
                'formation' => 'balanced',
                'bonuses' => app(\App\Game\Services\BonusResolver::class)->all($atk),
                'hungry' => (bool) $atk->hungry,
                'hospital_free' => app(TroopService::class)->freeHospitalBeds($atk),
            ],
            [
                'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 180]],
                'formation' => 'shield_wall',
                'bonuses' => app(\App\Game\Services\BonusResolver::class)->all($def),
                'hungry' => (bool) $def->hungry,
                'hospital_free' => app(TroopService::class)->freeHospitalBeds($def),
                'wall_bonus' => 0.0,
            ],
            $battleCfg,
            mode: 'pvp',
            seed: $seed,
        );

        Sanctum::actingAs($uAtk);
        $atkMarch = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $def->x,
            'to_y' => $def->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 150]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($atkMarch->arrives_at->copy()->addSecond());
        $marchService = app(MarchService::class);
        $marchService->setBattleSeed($seed);
        $marchService->finishDue($atk);
        $marchService->setBattleSeed(null);

        $report = BattleReport::query()->latest('id')->firstOrFail();
        $this->assertSame($expected['winner'], $report->winner);
        $this->assertSame($expected['attacker']['remaining_total'], $report->result['attacker']['remaining_total']);
        $this->assertSame($expected['defender']['remaining_total'], $report->result['defender']['remaining_total']);
        $this->assertSame($expected['defender']['wounded_total'], $report->result['defender']['wounded_total']);
        $this->assertSame($expected['defender']['dead_total'], $report->result['defender']['dead_total']);
        Carbon::setTestNow();
    }

    public function test_public_alliance_profile_card_from_rankings(): void
    {
        [, $leader] = $this->createPlayer('publead@andalus.test', 200);
        [, $member] = $this->createPlayer('pubmem@andalus.test', 150);
        [$uViewer, $viewer] = $this->createPlayer('pubview@andalus.test', 100);

        $alliance = $this->createAllianceWith($leader, [$member]);

        Sanctum::actingAs($uViewer);
        $res = $this->getJson("/api/v1/alliances/{$alliance->id}")->assertOk();

        $res->assertJsonPath('alliance.id', $alliance->id)
            ->assertJsonPath('alliance.tag', $alliance->tag)
            ->assertJsonPath('alliance.members_count', 2)
            ->assertJsonPath('alliance.leader_city_id', $leader->id)
            ->assertJsonPath('alliance.power', (int) $leader->power + (int) $member->power)
            ->assertJsonPath('alliance.is_mine', false)
            ->assertJsonPath('alliance.can_join', true)
            ->assertJsonCount(2, 'alliance.members');

        // Cross-kingdom alliance profile is rejected.
        $k2 = Kingdom::create(['slug' => 'granada-2', 'name' => 'غرناطة 2', 'timezone' => 'Asia/Riyadh', 'map_size' => 500]);
        $otherAlliance = Alliance::create([
            'kingdom_id' => $k2->id,
            'leader_city_id' => $leader->id,
            'name' => 'حلف بعيد',
            'tag' => 'FAR',
            'emblem' => 'sword',
            'join_mode' => Alliance::JOIN_OPEN,
            'power' => 0,
        ]);
        $this->getJson("/api/v1/alliances/{$otherAlliance->id}")
            ->assertStatus(422)
            ->assertJsonPath('code', 'different_kingdom');
    }

    public function test_review1_late_reinforcement_arriving_after_attack_does_not_participate(): void
    {
        [, $host] = $this->createPlayer('rev1host@andalus.test', 120, embassyLevel: 2, hospitalLevel: 5);
        [$uAlly, $ally] = $this->createPlayer('rev1ally@andalus.test', 200, embassyLevel: 1, hospitalLevel: 5);
        [$uAtk, $attacker] = $this->createPlayer('rev1atk@andalus.test', 150, embassyLevel: 0, hospitalLevel: 5);
        $this->createAllianceWith($host, [$ally]);

        $base = now()->copy();
        Carbon::setTestNow($base);

        // Attacker dispatches attack arriving at T+10.
        Sanctum::actingAs($uAtk);
        $atkMarch = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 120]],
        ])->assertOk()->json('march.id'));
        $atkMarch->arrives_at = $base->copy()->addSeconds(10);
        $atkMarch->save();

        // Ally dispatches reinforcement arriving LATER at T+20.
        Sanctum::actingAs($uAlly);
        $reinfMarch = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 180]],
        ])->assertOk()->json('march.id'));
        $reinfMarch->arrives_at = $base->copy()->addSeconds(20);
        $reinfMarch->save();

        // Host opens the app FIRST at T+30 -> late reinforcement becomes garrisoned BEFORE older attack settles!
        Carbon::setTestNow($base->copy()->addSeconds(30));
        $marchService = app(MarchService::class);
        $marchService->finishDue($host);
        $this->assertSame(March::STATUS_GARRISONED, $reinfMarch->fresh()->status);

        // Now attacker settles the older T+10 attack.
        $marchService->finishDue($attacker);

        $report = BattleReport::query()->latest('id')->firstOrFail();
        // Defender count MUST be host's 120 troops ONLY — late reinforcement (T+20 > T+10) must NOT participate!
        $this->assertSame(120, (int) $report->result['defender']['initial_total']);
        $this->assertSame(180, (int) ($reinfMarch->fresh()->troops[0]['count'] ?? 0));
        $this->assertNull(Mail::query()->where('city_id', $ally->id)->where('category', Mail::CATEGORY_BATTLE)->first());

        Carbon::setTestNow();
    }

    public function test_review2_withdraw_and_leave_after_attack_due_time_settle_battle_first(): void
    {
        [, $host] = $this->createPlayer('rev2host@andalus.test', 100, embassyLevel: 3, hospitalLevel: 5);
        [$uAlly1, $ally1] = $this->createPlayer('rev2ally1@andalus.test', 200, embassyLevel: 1, hospitalLevel: 5);
        [$uAlly2, $ally2] = $this->createPlayer('rev2ally2@andalus.test', 200, embassyLevel: 1, hospitalLevel: 5);
        [$uAtk, $attacker] = $this->createPlayer('rev2atk@andalus.test', 400, embassyLevel: 0, hospitalLevel: 5);
        $this->createAllianceWith($host, [$ally1, $ally2]);

        // Ally 1 garrisons 150 troops at Host.
        Sanctum::actingAs($uAlly1);
        $reinf1 = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 150]],
        ])->assertOk()->json('march.id'));
        Carbon::setTestNow($reinf1->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally1);
        $this->assertSame(March::STATUS_GARRISONED, $reinf1->fresh()->status);

        // Attack arrives at T+10.
        $t0 = now()->copy();
        Sanctum::actingAs($uAtk);
        $atk1 = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 180]],
        ])->assertOk()->json('march.id'));
        $atk1->arrives_at = $t0->copy()->addSeconds(10);
        $atk1->save();

        // At T+15 (after attack was due, BEFORE attacker calls finishDue), Ally 1 tries to withdraw!
        Carbon::setTestNow($t0->copy()->addSeconds(15));
        Sanctum::actingAs($uAlly1);
        $this->postJson("/api/v1/alliance/reinforcements/{$reinf1->id}/withdraw")->assertOk();

        // Battle MUST have been resolved first with Ally 1 participating (100 + 150 = 250), then survivors withdrawn!
        $report1 = BattleReport::query()->latest('id')->firstOrFail();
        $this->assertSame(250, (int) $report1->result['defender']['initial_total']);
        $ally1Mail = Mail::query()->where('city_id', $ally1->id)->where('category', Mail::CATEGORY_BATTLE)->latest('id')->first();
        $this->assertNotNull($ally1Mail);
        $reinf1->refresh();
        $this->assertSame(March::STATUS_RETURNING, $reinf1->status);
        $this->assertLessThan(150, (int) ($reinf1->troops[0]['count'] ?? 0));

        // Part B: Ally 2 garrisons at Host; attack arrives at T+10; at T+15 Ally 2 calls leave()!
        City::where('id', $host->id)->update(['shield_until' => null]);
        $host->refresh();
        $host->troops()->where('type', 'infantry')->update(['count' => 100, 'wounded' => 0]);

        Sanctum::actingAs($uAlly2);
        $reinf2 = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 150]],
        ])->assertOk()->json('march.id'));
        Carbon::setTestNow($reinf2->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally2);

        $t1 = now()->copy();
        Sanctum::actingAs($uAtk);
        $atk2 = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 180]],
        ])->assertOk()->json('march.id'));
        $atk2->arrives_at = $t1->copy()->addSeconds(10);
        $atk2->save();

        Carbon::setTestNow($t1->copy()->addSeconds(15));
        app(AllianceService::class)->leave($ally2);

        $report2 = BattleReport::query()->latest('id')->firstOrFail();
        $this->assertNotSame($report1->id, $report2->id);
        $this->assertSame(250, (int) $report2->result['defender']['initial_total']);
        $this->assertSame(March::STATUS_RETURNING, $reinf2->fresh()->status);

        Carbon::setTestNow();
    }

    public function test_review3_host_with_110_free_beds_suffers_zero_dead_and_report_uses_post_split_totals(): void
    {
        [, $host] = $this->createPlayer('rev3host@andalus.test', 250, embassyLevel: 2, hospitalLevel: 5);
        [$uAlly, $ally] = $this->createPlayer('rev3ally@andalus.test', 250, embassyLevel: 1, hospitalLevel: 1);
        [$uAtk, $attacker] = $this->createPlayer('rev3atk@andalus.test', 0, embassyLevel: 0, hospitalLevel: 5);
        $this->createAllianceWith($host, [$ally]);

        // Give Host EXACTLY 110 free hospital beds, and Ally EXACTLY 0 free beds.
        $troopService = app(TroopService::class);
        $hostCap = $troopService->hospitalCapacity($host);
        $this->assertGreaterThanOrEqual(110, $hostCap);
        Troop::where('city_id', $host->id)->where('type', 'infantry')->update(['wounded' => $hostCap - 110]);
        $this->assertSame(110, $troopService->freeHospitalBeds($host));

        $allyCap = $troopService->hospitalCapacity($ally);
        Troop::where('city_id', $ally->id)->where('type', 'infantry')->update(['wounded' => $allyCap]);
        $this->assertSame(0, $troopService->freeHospitalBeds($ally));

        // Attacker uses 670 T1 archers (drill_ground lv1 => cap 800) vs 500 defending T1 infantry (250 host + 250 ally)
        // so combined losses (~158) clearly exceed 110 while Host's share (~79) stays under 110.
        Building::updateOrCreate(['city_id' => $attacker->id, 'type' => 'drill_ground', 'plot' => 0], ['level' => 1]);
        Troop::updateOrCreate(['city_id' => $attacker->id, 'type' => 'archer', 'tier' => 1], ['count' => 670, 'wounded' => 0]);

        Sanctum::actingAs($uAlly);
        $reinf = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 250]],
        ])->assertOk()->json('march.id'));
        Carbon::setTestNow($reinf->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally);

        Sanctum::actingAs($uAtk);
        $atkMarch = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'archer', 'tier' => 1, 'count' => 670]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($atkMarch->arrives_at->copy()->addSecond());
        $marchService = app(MarchService::class);
        $marchService->setBattleSeed(555333);
        $marchService->finishDue($attacker);
        $marchService->setBattleSeed(null);

        $hostRow = Troop::where('city_id', $host->id)->where('type', 'infantry')->where('tier', 1)->firstOrFail();
        $hostRem = (int) $hostRow->count;
        $hostNewWounded = (int) $hostRow->wounded - ($hostCap - 110);
        $hostDead = 250 - $hostRem - $hostNewWounded;

        $allyMail = Mail::query()->where('city_id', $ally->id)->where('category', Mail::CATEGORY_BATTLE)->latest('id')->firstOrFail();
        $allyInfo = $allyMail->data['ally_reinforcement'];

        // Verify combined pre-cap losses exceeded 110 (so old pooled-beds rule would have killed host troops!).
        $this->assertGreaterThan(55, $hostNewWounded);
        $this->assertLessThanOrEqual(110, $hostNewWounded);
        // Host had 110 free beds and lost fewer than 110 -> Host MUST suffer 0 dead!
        $this->assertSame(0, $hostDead);
        // Ally had 0 free beds -> 0 new wounded, >0 dead, exact conservation.
        $this->assertSame(0, (int) $allyInfo['wounded_total']);
        $this->assertGreaterThan(0, (int) $allyInfo['dead_total']);
        $this->assertSame(250, (int) $allyInfo['remaining_total'] + (int) $allyInfo['wounded_total'] + (int) $allyInfo['dead_total']);

        // BattleReport totals & stack counts MUST come from post-split results, NOT raw simulator output.
        $report = BattleReport::query()->latest('id')->firstOrFail();
        $expectedRem = $hostRem + (int) $allyInfo['remaining_total'];
        $expectedWounded = $hostNewWounded + (int) $allyInfo['wounded_total'];
        $expectedDead = $hostDead + (int) $allyInfo['dead_total'];

        $this->assertSame($expectedRem, (int) $report->result['defender']['remaining_total']);
        $this->assertSame($expectedWounded, (int) $report->result['defender']['wounded_total']);
        $this->assertSame($expectedDead, (int) $report->result['defender']['dead_total']);
        $this->assertSame($expectedDead, (int) $report->result['defender']['stacks'][0]['dead']);
        $this->assertSame($expectedWounded, (int) $report->result['defender']['stacks'][0]['wounded']);
        $this->assertSame($expectedRem, (int) $report->result['defender']['stacks'][0]['remaining']);

        Carbon::setTestNow();
    }

    public function test_review4_cannot_attack_ally_at_dispatch_or_arrival(): void
    {
        [, $host] = $this->createPlayer('rev4host@andalus.test', 150, embassyLevel: 2);
        [$uAlly, $ally] = $this->createPlayer('rev4ally@andalus.test', 200);
        [$uSoonAlly, $soonAlly] = $this->createPlayer('rev4soon@andalus.test', 200);
        $alliance = $this->createAllianceWith($host, [$ally]);

        // Part A: Dispatching attack_city against an existing alliance mate is rejected with cannot_attack_ally.
        Sanctum::actingAs($uAlly);
        $this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
        ])->assertStatus(422)->assertJsonPath('code', 'cannot_attack_ally');

        // Part B: Dispatched before joining the alliance; attacker joins defender's alliance before arrival.
        Sanctum::actingAs($uSoonAlly);
        $atkMarch = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 80]],
        ])->assertOk()->json('march.id'));

        AllianceMember::create([
            'alliance_id' => $alliance->id,
            'city_id' => $soonAlly->id,
            'rank' => AllianceMember::RANK_R1,
            'last_active_at' => now(),
            'joined_at' => now(),
        ]);

        Carbon::setTestNow($atkMarch->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($soonAlly);

        // Returns safely with NO battle report and NO loot!
        $this->assertSame(0, BattleReport::query()->count());
        $atkMarch->refresh();
        $this->assertSame(March::STATUS_RETURNING, $atkMarch->status);
        $this->assertNull($atkMarch->battle_report_id);
        $this->assertNull($atkMarch->loot);

        // Part C: Attacker's own reinforcement row on target city must never defend against attacker.
        [, $host2] = $this->createPlayer('rev4host2@andalus.test', 100, embassyLevel: 2);
        [$uAtk2, $atk2] = $this->createPlayer('rev4atk2@andalus.test', 200);
        $ownGarrison = March::create([
            'city_id' => $atk2->id,
            'target_city_id' => $host2->id,
            'purpose' => March::PURPOSE_REINFORCE,
            'formation' => 'balanced',
            'from_x' => $atk2->x,
            'from_y' => $atk2->y,
            'to_x' => $host2->x,
            'to_y' => $host2->y,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 90]],
            'departs_at' => now()->subMinutes(5),
            'arrives_at' => now()->subMinutes(4),
            'status' => March::STATUS_GARRISONED,
        ]);

        Sanctum::actingAs($uAtk2);
        $atkMarch2 = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host2->x,
            'to_y' => $host2->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk()->json('march.id'));

        Carbon::setTestNow($atkMarch2->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($atk2);

        $report = BattleReport::query()->latest('id')->firstOrFail();
        $this->assertSame(100, (int) $report->result['defender']['initial_total']);
        $this->assertSame(90, (int) ($ownGarrison->fresh()->troops[0]['count'] ?? 0));

        Carbon::setTestNow();
    }

    public function test_review5_wiped_reinforcement_returns_at_uses_attack_arrives_at_not_now(): void
    {
        [, $host] = $this->createPlayer('rev5host@andalus.test', 0, embassyLevel: 2, hospitalLevel: 1);
        [$uAlly, $ally] = $this->createPlayer('rev5ally@andalus.test', 0, embassyLevel: 1, hospitalLevel: 5);
        [$uAtk, $attacker] = $this->createPlayer('rev5atk@andalus.test', 0, embassyLevel: 0, hospitalLevel: 5);
        $this->createAllianceWith($host, [$ally]);

        config(['game.map.march.march_cap_base' => 2000000]);
        Troop::updateOrCreate(['city_id' => $ally->id, 'type' => 'archer', 'tier' => 1], ['count' => 10, 'wounded' => 0]);
        Troop::updateOrCreate(['city_id' => $attacker->id, 'type' => 'cavalry', 'tier' => 1], ['count' => 1000000, 'wounded' => 0]);
        CityResource::query()->where('city_id', $attacker->id)->update(['amount' => 5000000]);

        Sanctum::actingAs($uAlly);
        $reinf = March::findOrFail($this->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $host->id,
            'troops' => [['type' => 'archer', 'tier' => 1, 'count' => 1]],
        ])->assertOk()->json('march.id'));
        $reinfTravel = max(1, (int) $reinf->departs_at->diffInSeconds($reinf->arrives_at));

        Carbon::setTestNow($reinf->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishDue($ally);

        Sanctum::actingAs($uAtk);
        $atkMarch = March::findOrFail($this->postJson('/api/v1/map/march', [
            'to_x' => $host->x,
            'to_y' => $host->y,
            'purpose' => 'attack_city',
            'formation' => 'balanced',
            'troops' => [['type' => 'cavalry', 'tier' => 1, 'count' => 1000000]],
        ])->assertOk()->json('march.id'));

        // Process the attack 90 seconds LATE (now() = arrives_at + 90s).
        Carbon::setTestNow($atkMarch->arrives_at->copy()->addSeconds(90));
        $marchService = app(MarchService::class);
        $marchService->setBattleSeed(10101);
        $marchService->finishDue($attacker);
        $marchService->setBattleSeed(null);

        $reinf->refresh();
        $this->assertSame(March::STATUS_RETURNING, $reinf->status);
        $expectedReturn = $atkMarch->arrives_at->copy()->addSeconds($reinfTravel);
        $this->assertTrue(
            $reinf->returns_at->equalTo($expectedReturn),
            "Expected returns_at {$expectedReturn->toIso8601String()}, got {$reinf->returns_at?->toIso8601String()}",
        );

        Carbon::setTestNow();
    }
}
