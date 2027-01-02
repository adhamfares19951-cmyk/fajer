<?php

namespace Tests\Feature;

use App\Game\Services\MailService;
use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\Mail;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** A shared report tells the alliance what really happened, from the side of the player who shared it. */
class BattleShareTest extends TestCase
{
    use RefreshDatabase;

    private function city(string $email, string $name): City
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh', 'map_size' => 500,
        ]);
        $this->postJson('/api/v1/auth/register', [
            'name' => 'أمير '.substr(md5($email), 0, 6),
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
            'device_id' => 'dev-'.md5($email),
        ])->assertCreated();
        $city = User::where('email', $email)->firstOrFail()->currentCity();
        DB::table('cities')->where('id', $city->id)->update(['name' => $name]);

        return $city->fresh();
    }

    private function alliance(City $leader, City ...$members): void
    {
        $alliance = Alliance::create([
            'kingdom_id' => $leader->kingdom_id, 'name' => 'حلف التقارير', 'tag' => 'RPT', 'emblem' => 'crescent',
            'join_mode' => Alliance::JOIN_OPEN, 'leader_city_id' => $leader->id, 'power' => 0,
        ]);
        foreach ([$leader, ...$members] as $i => $city) {
            AllianceMember::create([
                'alliance_id' => $alliance->id, 'city_id' => $city->id, 'rank' => $i === 0 ? 5 : 1,
                'honor_points' => 0, 'joined_at' => now(), 'last_active_at' => now(),
            ]);
        }
    }

    private function battle(City $attacker, City $defender, string $winner): BattleReport
    {
        return BattleReport::create([
            'attacker_city_id' => $attacker->id,
            'defender_city_id' => $defender->id,
            'mode' => 'pvp',
            'target_label' => $defender->name,
            'seed' => 1,
            'winner' => $winner,
            'input' => [],
            // The keys BattleSimulator writes.
            'result' => [
                'attacker' => ['initial_total' => 100, 'remaining_total' => 60, 'wounded_total' => 28, 'dead_total' => 12, 'stacks' => []],
                'defender' => ['initial_total' => 90, 'remaining_total' => 15, 'wounded_total' => 70, 'dead_total' => 5, 'stacks' => []],
                'loot' => [],
            ],
            'round_log' => [],
        ]);
    }

    /** @return array{0: array<string, mixed>, 1: array<string, mixed>} the chat message and the report behind it */
    private function share(City $sharer, City $reader, Mail $mail): array
    {
        Sanctum::actingAs(User::query()->findOrFail($sharer->user_id));
        $message = $this->postJson("/api/v1/mail/{$mail->id}/share")->assertCreated()->json();
        $message = $message['message'] ?? $message;

        Sanctum::actingAs(User::query()->findOrFail($reader->user_id));
        $report = $this->getJson("/api/v1/alliance/chat/{$message['id']}/battle-report")->assertOk()->json('report');

        return [$message, $report];
    }

    public function test_a_defender_shares_their_own_victory_with_the_real_losses(): void
    {
        $raider = $this->city('sh-raider@andalus.test', 'المغير');
        $me = $this->city('sh-me@andalus.test', 'الحصن');
        $friend = $this->city('sh-friend@andalus.test', 'الرفيق');
        $this->alliance($me, $friend);
        $mail = app(MailService::class)->sendBattleMail($me, $this->battle($raider, $me, 'defender'), 'defender');

        [$message, $report] = $this->share($me, $friend, $mail);

        $this->assertSame('المغير ضد الحصن — الفوز لـالحصن. خسائر: 40 مقابل 75.', $message['body']);
        $this->assertSame(40, $message['meta']['attacker_losses']);
        $this->assertSame(75, $message['meta']['defender_losses']);
        $this->assertSame('mail_battle_victory', $report['title_key']);
        $this->assertSame('المغير', $report['title']);
        $this->assertSame(['defender', 'victory', 'المغير'], [$report['data']['side'], $report['data']['outcome'], $report['data']['opponent']]);
    }

    public function test_an_attacker_shares_their_own_side(): void
    {
        $me = $this->city('sa-me@andalus.test', 'الغازي');
        $target = $this->city('sa-target@andalus.test', 'الهدف');
        $friend = $this->city('sa-friend@andalus.test', 'الرفيق');
        $this->alliance($me, $friend);
        $mail = app(MailService::class)->sendBattleMail($me, $this->battle($me, $target, 'defender'), 'attacker');

        [, $report] = $this->share($me, $friend, $mail);

        $this->assertSame(['attacker', 'defeat', 'الهدف'], [$report['data']['side'], $report['data']['outcome'], $report['data']['opponent']]);
    }

    public function test_a_reinforcing_ally_shares_from_the_defenders_side(): void
    {
        $raider = $this->city('sr-raider@andalus.test', 'المغير');
        $host = $this->city('sr-host@andalus.test', 'المضيف');
        $me = $this->city('sr-me@andalus.test', 'المساند');
        $this->alliance($me, $host);
        // The ally's city is not on the report at all; only their mail knows the side.
        $mail = app(MailService::class)->sendBattleMail($me, $this->battle($raider, $host, 'defender'), 'defender');

        [, $report] = $this->share($me, $host, $mail);

        $this->assertSame(['defender', 'victory', 'المغير'], [$report['data']['side'], $report['data']['outcome'], $report['data']['opponent']]);
    }

    public function test_a_draw_is_called_a_draw(): void
    {
        $raider = $this->city('sd-raider@andalus.test', 'المغير');
        $me = $this->city('sd-me@andalus.test', 'الحصن');
        $friend = $this->city('sd-friend@andalus.test', 'الرفيق');
        $this->alliance($me, $friend);
        $mail = app(MailService::class)->sendBattleMail($me, $this->battle($raider, $me, 'draw'), 'defender');

        [$message, $report] = $this->share($me, $friend, $mail);

        $this->assertStringContainsString('تعادل', $message['body']);
        $this->assertStringNotContainsString('الفوز', $message['body']);
        $this->assertSame('mail_battle_draw', $report['title_key']);
        $this->assertSame('draw', $report['data']['outcome']);
    }
}
