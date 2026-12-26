<?php

namespace Tests\Feature;

use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Batch19RankingTest extends TestCase
{
    use RefreshDatabase;

    private int $nextX = 100;

    private function createPlayerIn(Kingdom $kingdom, string $email, int $power): array
    {
        $tag = substr(md5($email), 0, 6);
        $user = User::create([
            'name' => "أمير {$tag}",
            'email' => $email,
            'password' => bcrypt('password123'),
        ]);

        $city = City::create([
            'user_id' => $user->id,
            'kingdom_id' => $kingdom->id,
            'name' => "مدينة {$tag}",
            'x' => $this->nextX++,
            'y' => 100,
            'palace_level' => 5,
            'power' => $power,
        ]);

        return [$user, $city];
    }

    public function test_city_rankings_sort_descending_by_power_same_kingdom_only_and_show_out_of_top_rank(): void
    {
        $k1 = Kingdom::create(['slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh', 'map_size' => 500]);
        $k2 = Kingdom::create(['slug' => 'sevilla', 'name' => 'إشبيلية', 'timezone' => 'Asia/Riyadh', 'map_size' => 500]);

        config(['game.rankings.rankings_top' => 2]);

        [, $cHigh] = $this->createPlayerIn($k1, 'high@andalus.test', 9000);
        [, $cMid] = $this->createPlayerIn($k1, 'mid@andalus.test', 5000);
        [$userLow, $cLow] = $this->createPlayerIn($k1, 'low@andalus.test', 1200);
        // Stronger city in ANOTHER kingdom -> must NOT appear in k1 rankings.
        $this->createPlayerIn($k2, 'other@andalus.test', 99999);

        Sanctum::actingAs($userLow);

        $res = $this->getJson('/api/v1/rankings?type=cities')->assertOk();
        $res->assertJsonPath('type', 'cities')
            ->assertJsonPath('limit', 2)
            ->assertJsonCount(2, 'entries')
            ->assertJsonPath('entries.0.city_id', $cHigh->id)
            ->assertJsonPath('entries.0.rank', 1)
            ->assertJsonPath('entries.1.city_id', $cMid->id)
            ->assertJsonPath('entries.1.rank', 2)
            ->assertJsonPath('my_entry.city_id', $cLow->id)
            ->assertJsonPath('my_entry.rank', 3)
            ->assertJsonPath('my_entry.power', 1200);
    }

    public function test_alliance_rankings_sum_members_power_same_kingdom_only_and_include_my_alliance(): void
    {
        $k1 = Kingdom::create(['slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh', 'map_size' => 500]);
        $k2 = Kingdom::create(['slug' => 'granada', 'name' => 'غرناطة', 'timezone' => 'Asia/Riyadh', 'map_size' => 500]);

        config(['game.rankings.rankings_top' => 1]);

        [, $c1] = $this->createPlayerIn($k1, 'a1@andalus.test', 4000);
        [, $c2] = $this->createPlayerIn($k1, 'a2@andalus.test', 3500);
        [$u3, $c3] = $this->createPlayerIn($k1, 'b1@andalus.test', 2000);
        [, $cOther] = $this->createPlayerIn($k2, 'k2@andalus.test', 50000);

        $aStrong = Alliance::create([
            'kingdom_id' => $k1->id,
            'leader_city_id' => $c1->id,
            'name' => 'صقور الأندلس',
            'tag' => 'FAL',
            'join_mode' => Alliance::JOIN_OPEN,
            'power' => 0,
        ]);
        AllianceMember::create(['alliance_id' => $aStrong->id, 'city_id' => $c1->id, 'rank' => AllianceMember::RANK_R5, 'joined_at' => now()]);
        AllianceMember::create(['alliance_id' => $aStrong->id, 'city_id' => $c2->id, 'rank' => AllianceMember::RANK_R1, 'joined_at' => now()]);

        $aMine = Alliance::create([
            'kingdom_id' => $k1->id,
            'leader_city_id' => $c3->id,
            'name' => 'حراس قرطبة',
            'tag' => 'CRD',
            'join_mode' => Alliance::JOIN_OPEN,
            'power' => 0,
        ]);
        AllianceMember::create(['alliance_id' => $aMine->id, 'city_id' => $c3->id, 'rank' => AllianceMember::RANK_R5, 'joined_at' => now()]);

        $aOther = Alliance::create([
            'kingdom_id' => $k2->id,
            'leader_city_id' => $cOther->id,
            'name' => 'حلف غرناطة',
            'tag' => 'GRN',
            'join_mode' => Alliance::JOIN_OPEN,
            'power' => 0,
        ]);
        AllianceMember::create(['alliance_id' => $aOther->id, 'city_id' => $cOther->id, 'rank' => AllianceMember::RANK_R5, 'joined_at' => now()]);

        Sanctum::actingAs($u3);

        $res = $this->getJson('/api/v1/rankings?type=alliances')->assertOk();
        $res->assertJsonPath('type', 'alliances')
            ->assertJsonCount(1, 'entries')
            ->assertJsonPath('entries.0.alliance_id', $aStrong->id)
            ->assertJsonPath('entries.0.power', 7500) // 4000 + 3500
            ->assertJsonPath('entries.0.members_count', 2)
            ->assertJsonPath('entries.0.rank', 1)
            ->assertJsonPath('my_entry.alliance_id', $aMine->id)
            ->assertJsonPath('my_entry.power', 2000)
            ->assertJsonPath('my_entry.rank', 2);
    }
}
