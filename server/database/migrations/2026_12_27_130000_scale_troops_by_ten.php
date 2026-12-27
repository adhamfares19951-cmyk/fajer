<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Batch 21 (troops ×10): multiply every live troop count by ten, once.
 *
 * The config of the same release makes each soldier ten times cheaper and weaker on paper, so
 * city power, wheat upkeep and carry load stay exactly the same. Timers and loot are not touched,
 * and finished marches, closed rallies and battle reports keep the numbers they had.
 *
 * Run it with the workers and the scheduler stopped (`php artisan down`), together with the new code.
 */
return new class extends Migration
{
    private const MARKER = 'batch21_scale_troops_by_ten';

    private const FACTOR = 10;

    public function up(): void
    {
        // Kept outside the transaction: MySQL commits implicitly on CREATE TABLE.
        if (! Schema::hasTable('data_migrations')) {
            Schema::create('data_migrations', function (Blueprint $table) {
                $table->string('key', 100)->primary();
                $table->timestamp('applied_at');
            });
        }

        DB::transaction(function () {
            // The marker commits together with the data, so a rerun can never multiply twice.
            $first = DB::table('data_migrations')->insertOrIgnore([
                'key' => self::MARKER,
                'applied_at' => now(),
            ]);
            if ($first === 0) {
                return;
            }

            DB::table('troops')->update([
                'count' => DB::raw('count * '.self::FACTOR),
                'wounded' => DB::raw('wounded * '.self::FACTOR),
            ]);

            $activeMarches = ['marching', 'garrisoned', 'rally_waiting', 'returning'];
            $activeRallies = ['gathering', 'marching'];

            // Participants first: their filter reads marches and rallies, which keep their status.
            $participants = DB::table('rally_participants')
                ->where(fn ($q) => $q
                    ->whereIn('rally_id', DB::table('rallies')->whereIn('status', $activeRallies)->select('id'))
                    ->orWhereIn('march_id', DB::table('marches')->whereIn('status', $activeMarches)->select('id')));
            foreach ($participants->lazyById(200) as $row) {
                DB::table('rally_participants')->where('id', $row->id)->update([
                    'troops' => $this->scaleStacks($row->troops),
                    'troops_count' => (int) $row->troops_count * self::FACTOR,
                ]);
            }

            DB::table('rallies')->whereIn('status', $activeRallies)->update([
                'max_troops' => DB::raw('max_troops * '.self::FACTOR),
            ]);

            foreach (DB::table('marches')->whereIn('status', $activeMarches)->lazyById(200) as $row) {
                DB::table('marches')->where('id', $row->id)->update(['troops' => $this->scaleStacks($row->troops)]);
            }

            foreach (DB::table('army_presets')->lazyById(200) as $row) {
                DB::table('army_presets')->where('id', $row->id)->update(['troops' => $this->scaleStacks($row->troops)]);
            }

            // Running training and healing: more soldiers, same finish time.
            $timers = DB::table('timed_actions')
                ->where('status', 'pending')
                ->whereIn('type', ['troop_train', 'troop_heal']);
            foreach ($timers->lazyById(200) as $row) {
                $payload = $this->scaleStack($this->decode($row->payload));
                if (isset($payload['stacks'])) {
                    $payload['stacks'] = array_map($this->scaleStack(...), $payload['stacks']);
                }
                DB::table('timed_actions')->where('id', $row->id)->update([
                    'payload' => json_encode($payload, JSON_THROW_ON_ERROR),
                ]);
            }
        });
    }

    public function down(): void
    {
        // Not reversible: armies change after the release, so dividing by ten would lose soldiers.
        // The marker stays, so migrating again after a rollback does not multiply twice.
    }

    private function scaleStacks(?string $json): string
    {
        return json_encode(array_map($this->scaleStack(...), $this->decode($json)), JSON_THROW_ON_ERROR);
    }

    /**
     * @param  array<string, mixed>  $stack
     * @return array<string, mixed>
     */
    private function scaleStack(array $stack): array
    {
        foreach (['count', 'wounded'] as $key) {
            if (isset($stack[$key])) {
                $stack[$key] = (int) $stack[$key] * self::FACTOR;
            }
        }

        return $stack;
    }

    /** @return array<mixed> */
    private function decode(?string $json): array
    {
        return json_decode($json ?? '[]', true, 512, JSON_THROW_ON_ERROR) ?? [];
    }
};
