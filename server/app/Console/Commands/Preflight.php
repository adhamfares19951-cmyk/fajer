<?php

namespace App\Console\Commands;

use App\Game\Services\CityPowerService;
use App\Models\City;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Night 2 / stage 7: a read-only launch check.
 *
 * Prints a table of تمام / تحذير / ممنوع (OK / WARN / FORBIDDEN) and fails when anything is
 * forbidden. It never prints a secret's value, only whether the secret is there.
 */
class Preflight extends Command
{
    protected $signature = 'game:preflight';

    protected $description = 'Read-only launch readiness check (never prints secret values)';

    private const OK = 'تمام';

    private const WARN = 'تحذير';

    private const FORBIDDEN = 'ممنوع';

    /** @var list<array{0: string, 1: string, 2: string}> */
    private array $rows = [];

    public function handle(CityPowerService $power): int
    {
        $this->rows = [];

        $this->checkEnvironment();
        $this->checkDatabase();
        $this->checkCacheAndQueue();
        $this->checkBilling();
        $this->checkScheduler();
        $this->checkBackup();
        $this->checkPower($power);

        $this->table(
            ['الفحص', 'الحالة', 'الملاحظة'],
            array_map(fn (array $row) => [$row[0], $row[1], $row[2]], $this->rows),
        );

        $forbidden = count(array_filter($this->rows, fn (array $row) => $row[1] === self::FORBIDDEN));
        $warnings = count(array_filter($this->rows, fn (array $row) => $row[1] === self::WARN));

        if ($forbidden > 0) {
            $this->error("{$forbidden} ممنوع، {$warnings} تحذير. ما بينفع الإطلاق هيك.");

            return self::FAILURE;
        }

        $this->info("ما في ممنوع. {$warnings} تحذير.");

        return self::SUCCESS;
    }

    private function add(string $check, string $state, string $note): void
    {
        $this->rows[] = [$check, $state, $note];
    }

    private function checkEnvironment(): void
    {
        $env = (string) config('app.env');
        $this->add('APP_ENV', $env === 'production' ? self::OK : self::FORBIDDEN, $env);

        $debug = (bool) config('app.debug');
        $this->add('APP_DEBUG', $debug ? self::FORBIDDEN : self::OK, $debug ? 'شغّال' : 'مسكّر');

        $key = (string) config('app.key');
        $this->add('APP_KEY', $key !== '' ? self::OK : self::FORBIDDEN, $key !== '' ? 'موجود' : 'ناقص');

        $url = (string) config('app.url');
        $https = str_starts_with($url, 'https://');
        $this->add('APP_URL', $https ? self::OK : self::FORBIDDEN, $https ? $url : 'مش https');
    }

    private function checkDatabase(): void
    {
        $driver = (string) config('database.default');
        $real = (string) (config("database.connections.{$driver}.driver") ?? $driver);
        $this->add('نوع قاعدة البيانات', $real === 'mysql' ? self::OK : self::FORBIDDEN, $real);

        try {
            DB::select('select 1');
            $this->add('الاتصال بقاعدة البيانات', self::OK, 'شغّال');
        } catch (\Throwable $e) {
            $this->add('الاتصال بقاعدة البيانات', self::FORBIDDEN, 'فشل');

            return;
        }

        try {
            $ran = Schema::hasTable('migrations')
                ? DB::table('migrations')->pluck('migration')->all()
                : [];
            $files = collect(glob(database_path('migrations/*.php')) ?: [])
                ->map(fn (string $path) => basename($path, '.php'))
                ->all();
            $pending = array_values(array_diff($files, $ran));
            $this->add(
                'الترحيلات',
                $pending === [] ? self::OK : self::FORBIDDEN,
                $pending === [] ? 'ما في ناقص' : count($pending).' ناقص',
            );
        } catch (\Throwable $e) {
            $this->add('الترحيلات', self::WARN, 'ما قدرت أتأكد');
        }
    }

    private function checkCacheAndQueue(): void
    {
        $cache = (string) config('cache.default');
        $this->add(
            'الكاش',
            in_array($cache, ['array', 'null'], true) ? self::FORBIDDEN : self::OK,
            $cache,
        );

        $queue = (string) config('queue.default');
        $this->add(
            'الطابور',
            $queue === 'sync' ? self::FORBIDDEN : self::OK,
            $queue,
        );
    }

    private function checkBilling(): void
    {
        $mode = (string) (config('game.shop.billing_mode') ?? 'fake');
        $this->add('وضع الدفع', $mode === 'fake' ? self::FORBIDDEN : self::OK, $mode);
    }

    private function checkScheduler(): void
    {
        // Laravel keeps no trace of schedule:run by itself. We look for the heartbeat this
        // project writes; with no trace at all we say so instead of guessing.
        $stamp = Cache::get('game:scheduler:heartbeat');

        if ($stamp === null) {
            $this->add('المجدول', self::WARN, 'ما بقدر أتأكد: ما في أثر');

            return;
        }

        $age = now()->diffInMinutes(\Illuminate\Support\Carbon::parse($stamp));
        $this->add(
            'المجدول',
            $age <= 5 ? self::OK : self::FORBIDDEN,
            $age <= 5 ? 'اشتغل قبل '.$age.' دقيقة' : 'آخر أثر قبل '.$age.' دقيقة',
        );
    }

    private function checkBackup(): void
    {
        $dir = storage_path('app/backups');
        $files = is_dir($dir) ? (glob($dir.'/*') ?: []) : [];

        if ($files === []) {
            $this->add('النسخة الاحتياطية', self::FORBIDDEN, 'ما في نسخة');

            return;
        }

        $newest = max(array_map(fn (string $path) => (int) filemtime($path), $files));
        $hours = (int) floor((time() - $newest) / 3600);

        $this->add(
            'النسخة الاحتياطية',
            $hours < 26 ? self::OK : self::FORBIDDEN,
            'عمرها '.$hours.' ساعة',
        );
    }

    private function checkPower(CityPowerService $power): void
    {
        $changed = 0;
        $seen = 0;

        City::query()->select('id')->chunkById(100, function ($cities) use ($power, &$changed, &$seen): void {
            foreach ($cities as $row) {
                $city = City::query()->find($row->id);
                if ($city === null) {
                    continue;
                }
                $seen++;
                if ($power->totalPower($city) !== (int) $city->power) {
                    $changed++;
                }
            }
        });

        $this->add(
            'قوة المدن',
            $changed === 0 ? self::OK : self::FORBIDDEN,
            $changed === 0
                ? $seen.' مدينة محدّثة'
                : $changed.' من '.$seen.' بدها game:recalc-power',
        );
    }
}
