<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/** Night 2 / stage 7: the launch check reads only, and never prints a secret. */
class PreflightTest extends TestCase
{
    use RefreshDatabase;

    public function test_preflight_fails_in_a_non_production_setup_and_never_prints_the_key(): void
    {
        $key = (string) config('app.key');
        $this->assertNotSame('', $key);

        $this->artisan('game:preflight')
            ->expectsOutputToContain('ممنوع')
            ->assertFailed();

        $output = \Artisan::output();
        $this->assertStringNotContainsString($key, $output);
    }

    public function test_preflight_touches_nothing(): void
    {
        $before = \DB::table('cities')->count();

        $this->artisan('game:preflight');

        $this->assertSame($before, \DB::table('cities')->count());
    }

    public function test_a_missing_backup_is_forbidden(): void
    {
        $dir = storage_path('app/backups');
        if (is_dir($dir)) {
            foreach (glob($dir.'/*') ?: [] as $file) {
                @unlink($file);
            }
        }

        $this->artisan('game:preflight')
            ->expectsOutputToContain('ما في نسخة')
            ->assertFailed();
    }
}
