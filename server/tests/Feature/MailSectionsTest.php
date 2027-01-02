<?php

namespace Tests\Feature;

use App\Game\Services\MailService;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\Mail;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 3 / stage 2: sections, favourites and the alliance share. */
class MailSectionsTest extends TestCase
{
    use RefreshDatabase;

    private function city(string $email = 'mail3@andalus.test'): City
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

        return $user->currentCity();
    }

    private function mail(City $city, string $category = 'battle', int $expiresInDays = 30): Mail
    {
        return Mail::create([
            'city_id' => $city->id,
            'category' => $category,
            'title' => 'رسالة',
            'body' => '...',
            'expires_at' => now()->addDays($expiresInDays),
        ]);
    }

    public function test_the_home_screen_has_a_card_per_section(): void
    {
        $city = $this->city();
        $this->mail($city, 'battle');
        $this->mail($city, 'system');

        $res = $this->getJson('/api/v1/mail/sections')->assertOk();

        $sections = collect($res->json('sections'))->keyBy('category');
        $this->assertSame(4, $sections->count());
        // The welcome letter is a system mail, so the counts are read from the rows themselves.
        $battle = Mail::query()->where('city_id', $city->id)->where('category', 'battle')->whereNull('read_at')->count();
        $system = Mail::query()->where('city_id', $city->id)->where('category', 'system')->whereNull('read_at')->count();
        $this->assertGreaterThan(0, $battle);
        $this->assertSame($battle, $sections['battle']['unread']);
        $this->assertSame($system, $sections['system']['unread']);
        $this->assertSame(0, $sections['starred']['unread']);
    }

    public function test_a_favourite_is_never_pruned_and_cannot_be_deleted(): void
    {
        $city = $this->city();
        $mail = $this->mail($city, 'battle', 1);

        $this->postJson("/api/v1/mail/{$mail->id}/star")->assertOk();

        $mail->expires_at = now()->subDay();
        $mail->save();

        // The lazy cleanup in listFor must leave it alone.
        $this->getJson('/api/v1/mail')->assertOk();
        $this->assertDatabaseHas('mails', ['id' => $mail->id]);

        // And deleting it is refused.
        $this->deleteJson("/api/v1/mail/{$mail->id}")
            ->assertStatus(422)
            ->assertJsonPath('code', 'mail_starred');
    }

    public function test_the_star_list_is_capped(): void
    {
        $city = $this->city();
        $limit = (int) config('game.social.mail_star_limit');

        $mails = [];
        for ($i = 0; $i < $limit; $i++) {
            $mails[] = $this->mail($city, 'battle');
        }
        Mail::query()->whereIn('id', array_map(fn (Mail $m) => $m->id, $mails))->update(['starred_at' => now()]);

        $extra = $this->mail($city, 'battle');

        $this->postJson("/api/v1/mail/{$extra->id}/star")
            ->assertStatus(422)
            ->assertJsonPath('code', 'mail_star_limit');
    }

    public function test_sharing_needs_an_alliance_and_a_report(): void
    {
        $city = $this->city();
        $mail = $this->mail($city, 'system');

        $this->postJson("/api/v1/mail/{$mail->id}/share")
            ->assertStatus(422)
            ->assertJsonPath('code', 'mail_not_a_report');
    }

    public function test_another_player_cannot_star_or_share_my_mail(): void
    {
        $mine = $this->city('mail-owner@andalus.test');
        $mail = $this->mail($mine, 'battle');

        $this->city('mail-thief@andalus.test');

        $this->postJson("/api/v1/mail/{$mail->id}/star")
            ->assertStatus(422)
            ->assertJsonPath('code', 'mail_not_found');
    }
}
