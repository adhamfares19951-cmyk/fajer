<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class ProductionReadinessTest extends TestCase
{
    use RefreshDatabase;

    public function test_health_endpoint_returns_only_status_publicly_and_details_only_with_valid_secret(): void
    {
        config()->set('app.health_secret', 'super-secret-health-key');

        // Public request (no header): returns ONLY `status`, no `checks` leaked.
        $public = $this->getJson('/api/v1/health')
            ->assertOk()
            ->assertExactJson(['status' => 'ok']);
        $this->assertArrayNotHasKey('checks', $public->json());

        // Wrong secret header: still returns ONLY `status`.
        $this->withHeader('X-Health-Secret', 'wrong-key')
            ->getJson('/api/v1/health')
            ->assertOk()
            ->assertExactJson(['status' => 'ok']);

        // Valid secret header: returns full database, redis/cache, and queue diagnostics.
        $this->withHeader('X-Health-Secret', 'super-secret-health-key')
            ->getJson('/api/v1/health')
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

    public function test_backup_database_warns_without_failing_when_backup_disk_unset_and_uploads_to_s3_when_set(): void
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

            // 1) When BACKUP_DISK is unset, warns without failing and prunes local backups to 14.
            config()->set('filesystems.backup_disk', null);
            $this->artisan('game:backup-db', [
                '--keep' => 14,
                '--dir' => $tmpDir,
            ])->assertExitCode(0);

            $remaining = glob("{$tmpDir}/fajer-*.gz") ?: [];
            $this->assertCount(14, $remaining);

            // 2) When BACKUP_DISK is configured (e.g. s3), uploads backup to that disk.
            Storage::fake('s3');
            config()->set('filesystems.backup_disk', 's3');

            $this->artisan('game:backup-db', [
                '--keep' => 14,
                '--dir' => $tmpDir,
            ])->assertExitCode(0);

            $uploaded = Storage::disk('s3')->files('backups');
            $this->assertCount(1, $uploaded);
            $this->assertStringEndsWith('.gz', $uploaded[0]);
        } finally {
            foreach (glob("{$tmpDir}/*") ?: [] as $f) {
                @unlink($f);
            }
            @rmdir($tmpDir);
        }
    }
}
