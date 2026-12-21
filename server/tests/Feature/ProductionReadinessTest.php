<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ProductionReadinessTest extends TestCase
{
    use RefreshDatabase;

    public function test_health_endpoint_reports_database_cache_and_queue_status(): void
    {
        $this->getJson('/api/v1/health')
            ->assertOk()
            ->assertJsonPath('status', 'ok')
            ->assertJsonPath('checks.database.ok', true)
            ->assertJsonPath('checks.redis.ok', true)
            ->assertJsonPath('checks.queue.ok', true);
    }

    public function test_daily_log_channel_retains_14_days_by_default(): void
    {
        $this->assertSame('daily', config('logging.channels.daily.driver'));
        $this->assertEquals(14, (int) config('logging.channels.daily.max_files'));
    }

    public function test_backup_database_command_creates_gzip_and_prunes_beyond_14_backups(): void
    {
        $tmpDir = storage_path('app/backups_test_' . uniqid('', true));
        mkdir($tmpDir, 0750, true);

        try {
            // Seed 16 older dummy backup files so retention (keep=14) must prune 3 after creating 1 new backup.
            for ($i = 1; $i <= 16; $i++) {
                $path = sprintf('%s/fajer-2026-01-%02d_03-00-00.sql.gz', $tmpDir, $i);
                file_put_contents($path, gzencode("old backup {$i}"));
                touch($path, time() - (20 - $i) * 3600);
            }

            $this->artisan('game:backup-db', [
                '--keep' => 14,
                '--dir' => $tmpDir,
            ])->assertExitCode(0);

            $remaining = glob("{$tmpDir}/fajer-*.gz") ?: [];
            $this->assertCount(14, $remaining);
        } finally {
            foreach (glob("{$tmpDir}/*") ?: [] as $f) {
                @unlink($f);
            }
            @rmdir($tmpDir);
        }
    }
}
