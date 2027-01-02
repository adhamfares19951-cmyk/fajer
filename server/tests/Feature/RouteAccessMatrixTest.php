<?php

namespace Tests\Feature;

use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Routing\Route as RoutingRoute;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/**
 * Night 4 / stage 1: who may see and who may change.
 *
 * Two rules, and both fail on a route nobody thought about:
 * 1. every protected route refuses a guest with 401;
 * 2. every protected route with an id in its URL is named in MATRIX below, and a foreign id
 *    never answers 200.
 */
class RouteAccessMatrixTest extends TestCase
{
    use RefreshDatabase;

    /**
     * Every protected route that carries an id, and the status a foreign id must get.
     * A new parameterised route that is not here fails the completeness test on purpose.
     */
    private const MATRIX = [
        'GET api/v1/buildings/{type}/levels' => 404,
        'POST api/v1/city/buildings/{building}/upgrade' => 404,
        'POST api/v1/city/buildings/{building}/demolish' => 404,
        'POST api/v1/city/actions/{action}/cancel' => 404,
        'POST api/v1/city/actions/{action}/speedup' => 404,
        'POST api/v1/city/actions/{action}/smart-speedup/preview' => 404,
        'POST api/v1/city/actions/{action}/smart-speedup' => 404,
        'POST api/v1/city/troops/upgrade/{action}/cancel' => 404,
        'POST api/v1/city/research/{action}/cancel' => 404,
        'POST api/v1/city/heroes/{heroKey}/recruit' => 422,
        'POST api/v1/city/heroes/{heroKey}/level-up' => 422,
        'POST api/v1/city/heroes/{heroKey}/books' => 422,
        'POST api/v1/city/heroes/{heroKey}/books/preview' => 422,
        'POST api/v1/city/heroes/{heroKey}/star-up' => 422,
        'POST api/v1/city/heroes/{heroKey}/convert-shards' => 422,
        'POST api/v1/city/emir/items/{item}/equip' => 404,
        'POST api/v1/city/emir/items/{item}/unequip' => 404,
        'POST api/v1/city/forge/items/{item}/dismantle' => 404,
        'POST api/v1/city/emir/items/{item}/gems/socket' => 404,
        'POST api/v1/city/emir/items/{item}/gems/unsocket' => 404,
        'POST api/v1/city/emir/loadouts/{slotIndex}/apply' => 422,
        'POST api/v1/social/friends/{city}' => 422,
        'POST api/v1/social/friends/{city}/accept' => 422,
        'POST api/v1/social/friends/{city}/decline' => 422,
        'DELETE api/v1/social/friends/{city}' => 422,
        'GET api/v1/social/messages/{city}' => 422,
        'POST api/v1/social/messages/{city}' => 422,
        'POST api/v1/social/messages/{city}/read' => 422,
        'POST api/v1/mail/{mail}/read' => 404,
        'POST api/v1/mail/{mail}/claim' => 404,
        'POST api/v1/mail/{mail}/star' => 404,
        'DELETE api/v1/mail/{mail}/star' => 404,
        'POST api/v1/mail/{mail}/share' => 404,
        'DELETE api/v1/mail/{mail}' => 404,
        'DELETE api/v1/map/favorites/{id}' => 404,
        'POST api/v1/map/march/{id}/recall' => 404,
        'PUT api/v1/map/army-presets/{slot}' => 422,
        'GET api/v1/alliances/{alliance}' => 404,
        'POST api/v1/alliances/{alliance}/join' => 404,
        'PUT api/v1/alliances/{alliance}/settings' => 422,
        'PATCH api/v1/alliances/{alliance}/settings' => 422,
        'GET api/v1/alliance/reinforcements/target/{cityId}' => 422,
        'POST api/v1/alliance/reinforcements/{marchId}/withdraw' => 404,
        'POST api/v1/alliance/reinforcements/{marchId}/send-back' => 404,
        'GET api/v1/alliance/rallies/{rally}' => 404,
        'POST api/v1/alliance/rallies/{rally}/preview' => 404,
        'POST api/v1/alliance/rallies/{rally}/join' => 404,
        'POST api/v1/alliance/rallies/{rally}/withdraw' => 404,
        'POST api/v1/alliance/rallies/{rally}/kick/{participant}' => 404,
        'POST api/v1/alliance/rallies/{rally}/cancel' => 404,
        'POST api/v1/alliance/requests/{joinRequest}/respond' => 404,
        'POST api/v1/alliance/members/{member}/rank' => 404,
        'POST api/v1/alliance/members/{member}/kick' => 404,
        'POST api/v1/alliance/help/{action}' => 404,
        'GET api/v1/alliance/chat/{message}/battle-report' => 404,
        'GET api/v1/players/{cityId}' => 404,
        'POST api/v1/pets/{petKey}/unlock' => 422,
        'POST api/v1/pets/{petKey}/activate' => 422,
        'POST api/v1/pets/{petKey}/feed' => 422,
        'DELETE api/v1/settings/blocks/{cityId}' => 422,
    ];


    /**
     * Routes that may answer 200 for another player's id, and why. Each one is either a public
     * read with nothing private in it, or a no-op on something the caller never had.
     */
    private const ALLOWED_200 = [
        // The building-level table is the same for everyone; {type} is a name, not an id.
        'GET api/v1/buildings/{type}/levels' => 'public table, no player data',
        // Declining, unblocking and marking read are no-ops when there was nothing to change.
        'POST api/v1/social/friends/{city}/decline' => 'no-op when no request is waiting',
        'POST api/v1/social/messages/{city}/read' => 'no-op when the thread is empty',
        'DELETE api/v1/settings/blocks/{cityId}' => 'no-op when the player was never blocked',
        // A thread with a stranger is empty, and a profile card is public by design.
        'GET api/v1/social/messages/{city}' => 'empty thread with a stranger',
        'GET api/v1/players/{cityId}' => 'public profile card',
    ];

    /** Keys that must never appear in an answer about another player. */
    private const PRIVATE_KEYS = ['email', 'device_id', 'device_name', 'ip', 'ip_address', 'last_seen', 'last_seen_at', 'password'];

    /** @return array<int, string> "VERB api/v1/path" for every protected route. */
    private function protectedRoutes(): array
    {
        $out = [];

        /** @var RoutingRoute $route */
        foreach (Route::getRoutes() as $route) {
            $uri = $route->uri();
            if (! str_starts_with($uri, 'api/v1/')) {
                continue;
            }
            if (! in_array('auth:sanctum', $route->gatherMiddleware(), true)) {
                continue;
            }
            foreach ($route->methods() as $verb) {
                if (in_array($verb, ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'], true)) {
                    $out[] = $verb.' '.$uri;
                }
            }
        }

        sort($out);

        return $out;
    }

    private function player(string $email): User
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

        return User::where('email', $email)->firstOrFail();
    }

    public function test_every_protected_route_refuses_a_guest(): void
    {
        $this->app['auth']->forgetGuards();

        $leaks = [];
        foreach ($this->protectedRoutes() as $entry) {
            [$verb, $uri] = explode(' ', $entry, 2);
            $url = '/'.preg_replace('/\{[^}]+\}/', '1', $uri);

            $status = $this->json($verb, $url)->getStatusCode();
            if ($status !== 401) {
                $leaks[] = "{$entry} answered {$status}";
            }
        }

        $this->assertSame([], $leaks, 'these protected routes did not answer 401 to a guest');
    }

    public function test_every_route_with_an_id_is_in_the_matrix(): void
    {
        $missing = [];
        foreach ($this->protectedRoutes() as $entry) {
            if (! str_contains($entry, '{')) {
                continue;
            }
            if (! array_key_exists($entry, self::MATRIX) && ! array_key_exists($entry, self::ALLOWED_200)) {
                $missing[] = $entry;
            }
        }

        $this->assertSame([], $missing, 'new routes with an id must be added to MATRIX with who may reach them');
    }

    public function test_a_foreign_id_never_answers_200(): void
    {
        $mine = $this->player('matrix-mine@andalus.test');
        $theirs = $this->player('matrix-theirs@andalus.test');

        // One real object of the other player that every id-shaped probe can point at.
        $theirCity = $theirs->currentCity();
        $theirMail = DB::table('mails')->where('city_id', $theirCity->id)->value('id');
        $theirBuilding = DB::table('buildings')->where('city_id', $theirCity->id)->value('id');

        Sanctum::actingAs($mine);

        $problems = [];
        foreach (self::MATRIX as $entry => $expected) {
            [$verb, $uri] = explode(' ', $entry, 2);

            $url = str_replace(
                ['{city}', '{cityId}', '{alliance}', '{mail}', '{building}', '{action}', '{marchId}', '{member}', '{joinRequest}', '{rally}', '{message}', '{id}', '{item}', '{participant}', '{slotIndex}', '{slot}', '{type}', '{heroKey}', '{petKey}'],
                [(string) $theirCity->id, (string) $theirCity->id, '999999', (string) ($theirMail ?? 999999), (string) ($theirBuilding ?? 999999), '999999', '999999', '999999', '999999', '999999', '999999', '999999', '999999', '999999', '1', '1', 'farm', 'hero_1', 'falcon'],
                $uri,
            );

            $response = $this->json($verb, '/'.$url);
            $status = $response->getStatusCode();

            if ($status === 200 && ! array_key_exists($entry, self::ALLOWED_200)) {
                $problems[] = "{$entry} answered 200 for another player's id";
            }

            if ($status === 200 && array_key_exists($entry, self::ALLOWED_200)) {
                foreach (self::PRIVATE_KEYS as $key) {
                    if (array_key_exists($key, (array) $response->json())) {
                        $problems[] = "{$entry} leaked [{$key}] about another player";
                    }
                }

                if ($entry === 'GET api/v1/social/messages/{city}') {
                    $messages = (array) ($response->json('messages') ?? []);
                    if ($messages !== []) {
                        $problems[] = 'a stranger\'s thread came back with messages in it';
                    }
                }
            }
        }

        $this->assertSame([], $problems, 'a foreign id was accepted, or a public answer leaked');
    }
}
