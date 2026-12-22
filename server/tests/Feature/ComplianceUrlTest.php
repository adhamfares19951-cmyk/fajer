<?php

namespace Tests\Feature;

use Illuminate\Support\Env;
use Tests\TestCase;

/** The Google Play links follow the deployed domain, never a fixed or local one. */
class ComplianceUrlTest extends TestCase
{
    private const KEYS = ['APP_URL', 'GAME_PRIVACY_POLICY_URL', 'GAME_ACCOUNT_DELETE_URL', 'GAME_TERMS_URL'];

    /** @var array<string, string|null> */
    private array $before = [];

    protected function setUp(): void
    {
        parent::setUp();
        foreach (self::KEYS as $key) {
            $this->before[$key] = Env::get($key);
        }
    }

    protected function tearDown(): void
    {
        $this->setEnv($this->before);
        parent::tearDown();
    }

    public function test_links_are_built_from_app_url(): void
    {
        $this->setEnv(['APP_URL' => 'https://api.fajr-andalus.com/'] + array_fill_keys(self::KEYS, null));
        config(['game.shop' => require config_path('game/shop.php')]);

        $this->getJson('/api/v1/privacy')
            ->assertOk()
            ->assertJsonPath('privacy_policy_url', 'https://api.fajr-andalus.com/privacy')
            ->assertJsonPath('terms_url', 'https://api.fajr-andalus.com/privacy#terms');
        $this->assertSame('https://api.fajr-andalus.com/account/delete', config('game.shop.account_delete_url'));
    }

    public function test_production_example_does_not_pin_the_links_to_another_domain(): void
    {
        $example = (string) file_get_contents(base_path('.env.production.example'));

        $this->assertMatchesRegularExpression('/^APP_URL=https:\/\//m', $example);
        $this->assertDoesNotMatchRegularExpression('/^GAME_(PRIVACY_POLICY|ACCOUNT_DELETE|TERMS)_URL=/m', $example);
    }

    /** @param array<string, string|null> $values */
    private function setEnv(array $values): void
    {
        foreach ($values as $key => $value) {
            if ($value === null) {
                Env::getRepository()->clear($key);
            } else {
                Env::getRepository()->set($key, $value);
            }
        }
    }
}
