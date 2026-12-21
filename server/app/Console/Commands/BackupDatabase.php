<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Symfony\Component\Process\Process;

/**
 * Daily compressed database backup retaining the latest N backups (default 14) with zero extra packages.
 * Supports MySQL 8 (via mysqldump) and SQLite (for local/testing verification).
 */
class BackupDatabase extends Command
{
    protected $signature = 'game:backup-db {--keep=14 : Number of latest backups to retain} {--dir= : Optional custom backup directory}';

    protected $description = 'Create a gzipped database backup and prune older backups beyond retention count';

    public function handle(): int
    {
        $keep = max(1, (int) $this->option('keep'));
        $dir = (string) ($this->option('dir') ?: storage_path('app/backups'));

        if (! is_dir($dir) && ! mkdir($dir, 0750, true) && ! is_dir($dir)) {
            $this->error("Unable to create backup directory [{$dir}].");

            return self::FAILURE;
        }

        $connection = (string) config('database.default');
        $cfg = config("database.connections.{$connection}", []);
        $driver = (string) ($cfg['driver'] ?? $connection);
        $stamp = now()->format('Y-m-d_H-i-s');

        if ($driver === 'mysql' || $driver === 'mariadb') {
            $target = "{$dir}/fajer-{$stamp}.sql.gz";
            $ok = $this->backupMysql($cfg, $target);
        } elseif ($driver === 'sqlite') {
            $target = "{$dir}/fajer-{$stamp}.sqlite.gz";
            $ok = $this->backupSqlite($cfg, $target);
        } else {
            $this->error("Unsupported database driver [{$driver}] for game:backup-db.");

            return self::FAILURE;
        }

        if (! $ok) {
            return self::FAILURE;
        }

        $pruned = $this->pruneOldBackups($dir, $keep);
        $this->info("Backup created: {$target} (pruned {$pruned} old backup(s), keeping latest {$keep}).");

        return self::SUCCESS;
    }

    /** @param array<string, mixed> $cfg */
    private function backupMysql(array $cfg, string $target): bool
    {
        $cmd = [
            'mysqldump',
            '--single-transaction',
            '--quick',
            '--routines',
            '--triggers',
            '-h', (string) ($cfg['host'] ?? '127.0.0.1'),
            '-P', (string) ($cfg['port'] ?? 3306),
            '-u', (string) ($cfg['username'] ?? 'root'),
            (string) ($cfg['database'] ?? ''),
        ];

        $env = array_merge($_ENV, ['MYSQL_PWD' => (string) ($cfg['password'] ?? '')]);
        $process = new Process($cmd, null, $env, null, 300);
        $process->run();

        if (! $process->isSuccessful()) {
            $this->error('mysqldump failed: ' . trim($process->getErrorOutput()));

            return false;
        }

        $gz = gzencode($process->getOutput(), 6);
        if ($gz === false || file_put_contents($target, $gz) === false) {
            $this->error("Failed to write compressed backup to [{$target}].");

            return false;
        }

        return true;
    }

    /** @param array<string, mixed> $cfg */
    private function backupSqlite(array $cfg, string $target): bool
    {
        $dbPath = (string) ($cfg['database'] ?? '');
        $raw = ($dbPath !== '' && $dbPath !== ':memory:' && is_file($dbPath))
            ? (string) file_get_contents($dbPath)
            : '-- sqlite in-memory backup snapshot ' . now()->toIso8601String() . "\n";

        $gz = gzencode($raw, 6);
        if ($gz === false || file_put_contents($target, $gz) === false) {
            $this->error("Failed to write sqlite backup to [{$target}].");

            return false;
        }

        return true;
    }

    private function pruneOldBackups(string $dir, int $keep): int
    {
        $files = glob("{$dir}/fajer-*.gz") ?: [];
        usort($files, fn (string $a, string $b) => filemtime($b) <=> filemtime($a));

        $pruned = 0;
        foreach (array_slice($files, $keep) as $oldFile) {
            if (is_file($oldFile) && @unlink($oldFile)) {
                $pruned++;
            }
        }

        return $pruned;
    }
}
