<?php

namespace Tests\Feature;

use Tests\TestCase;

/**
 * Night 4 / stage 2: the lock order, read from the services themselves.
 *
 * Two taps at the same moment cannot be reproduced inside one PHPUnit process, so the sequential
 * half lives in DoubleTapTest and this file checks the shape the safety depends on: the row that
 * carries the decision is locked, the guard that reads it comes after the lock, and the whole thing
 * runs inside one transaction. It also pins the lock order of the pairs that share rows, so a later
 * edit cannot quietly reverse one of them and bring the deadlocks back.
 */
class LockOrderTest extends TestCase
{
    /** The body of one method, braces balanced, from the source file. */
    private function body(string $file, string $method): string
    {
        $path = base_path($file);
        $this->assertFileExists($path);

        $src = (string) file_get_contents($path);
        $start = strpos($src, 'function '.$method.'(');
        $this->assertNotFalse($start, "{$file} has no {$method}()");

        $open = strpos($src, '{', (int) $start);
        $this->assertNotFalse($open, "{$file}::{$method}() has no body");

        $depth = 0;
        $length = strlen($src);
        for ($i = (int) $open; $i < $length; $i++) {
            if ($src[$i] === '{') {
                $depth++;
            } elseif ($src[$i] === '}') {
                $depth--;
                if ($depth === 0) {
                    return substr($src, (int) $open, $i - (int) $open + 1);
                }
            }
        }

        $this->fail("Unbalanced braces in {$file}::{$method}()");
    }

    private function position(string $body, string $needle, string $where): int
    {
        $at = strpos($body, $needle);
        $this->assertNotFalse($at, "{$where} no longer contains [{$needle}]");

        return (int) $at;
    }

    /**
     * Every action that grants or spends: the lock comes first, the guard that reads the locked row
     * comes after it, and both sit inside a transaction.
     *
     * Each row is [file, the method that opens the transaction, the method that locks and decides,
     * the guard it reads]. The two differ only where a wrapper opens the transaction around a shared
     * body that also serves the preview.
     */
    public function test_every_granting_or_spending_action_decides_after_it_locks(): void
    {
        $matrix = [
            ['app/Game/Services/MailService.php', 'claim', 'claim', 'already_claimed'],
            ['app/Game/Services/MailService.php', 'claimAll', 'claimAll', 'claimed_at'],
            ['app/Game/Services/HeroService.php', 'useBooks', 'applyBooks', 'hero_level_capped'],
            ['app/Game/Services/GiftCodeService.php', 'redeem', 'redeem', 'gift_code_used'],
            ['app/Game/Services/EmirService.php', 'claimDailyChest', 'claimDailyChest', 'daily_chest_not_ready'],
            ['app/Game/Services/EmirService.php', 'claimStarterChest', 'claimStarterChest', 'starter_chest_claimed'],
            ['app/Game/Services/EventService.php', 'claimDailyChest', 'claimDailyChest', 'already_claimed'],
            ['app/Game/Services/EventService.php', 'claimSignIn', 'claimSignIn', 'already_signed_in'],
            ['app/Game/Services/ShopVipService.php', 'claimDailyVip', 'claimDailyVip', 'already_claimed'],
            ['app/Game/Services/BuildingService.php', 'cancel', 'cancel', 'action_done'],
            ['app/Game/Services/BuildingService.php', 'speedup', 'speedup', 'not_free_yet'],
            ['app/Game/Services/MarchService.php', 'dispatch', 'dispatch', 'march_slots_full'],
            ['app/Game/Services/InventoryService.php', 'use', 'use', 'not_enough_items'],
            ['app/Game/Services/SmartSpeedupService.php', 'confirm', 'confirm', 'inventory->use'],
            ['app/Game/Services/BattleShareService.php', 'postShare', 'postShare', 'report_already_shared'],
        ];

        foreach ($matrix as [$file, $transactionMethod, $method, $guard]) {
            $where = "{$file}::{$method}()";
            $body = $this->body($file, $method);

            $this->assertStringContainsString(
                'DB::transaction',
                $this->body($file, $transactionMethod),
                "{$file}::{$transactionMethod}() must decide inside one transaction",
            );

            $lock = $this->position($body, 'lockForUpdate', $where);
            $guardAt = $this->position($body, $guard, $where);

            $this->assertGreaterThan(
                $lock,
                $guardAt,
                "{$where} reads [{$guard}] before it locks the row, so two taps can both pass the check",
            );
        }
    }

    /**
     * The timer and the city are locked by both a building cancel and an inventory speedup. Both must
     * take them in the same order: the timer first, the city second.
     */
    public function test_a_speedup_locks_the_timer_before_the_city(): void
    {
        $use = $this->body('app/Game/Services/InventoryService.php', 'use');

        $action = $this->position($use, 'TimedAction::query()->lockForUpdate()', 'InventoryService::use()');
        $city = $this->position($use, 'City::query()->lockForUpdate()', 'InventoryService::use()');

        $this->assertLessThan(
            $city,
            $action,
            'InventoryService::use() locks the city before the timer, the reverse of BuildingService, so a '
            .'speedup and a cancel of the same timer can deadlock',
        );
    }

    /** The building side of the same pair, so the two cannot drift apart again. */
    public function test_the_building_timer_is_locked_before_the_city(): void
    {
        foreach (['cancel', 'finish'] as $method) {
            $body = $this->body('app/Game/Services/BuildingService.php', $method);
            $where = "BuildingService::{$method}()";

            $action = $this->position($body, 'TimedAction::query()->lockForUpdate()', $where);
            $city = $this->position($body, 'City::query()->lockForUpdate()', $where);

            $this->assertLessThan($city, $action, "{$where} locks the city before the timer");
        }

        // speedup() never needs the city row, but it must still take the timer first.
        $speedup = $this->body('app/Game/Services/BuildingService.php', 'speedup');
        $this->position($speedup, 'TimedAction::query()->lockForUpdate()', 'BuildingService::speedup()');
        $this->assertStringNotContainsString(
            'City::query()->lockForUpdate()',
            $speedup,
            'BuildingService::speedup() started locking the city; if that is intended it must take the timer first',
        );
    }

    /** The smart speedup must pick its item against the locked timer, not against a stale copy. */
    public function test_the_smart_speedup_picks_inside_the_lock(): void
    {
        $body = $this->body('app/Game/Services/SmartSpeedupService.php', 'confirm');
        $where = 'SmartSpeedupService::confirm()';

        $lock = $this->position($body, 'lockForUpdate', $where);
        $pick = $this->position($body, '$this->preview(', $where);
        $spend = $this->position($body, 'inventory->use', $where);

        $this->assertLessThan($pick, $lock, "{$where} picks the item before the timer is locked");
        $this->assertLessThan($spend, $pick, "{$where} spends before it picks");
    }
}
