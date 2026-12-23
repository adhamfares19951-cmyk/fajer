<?php

namespace App\Console\Commands;

use App\Game\Services\AllianceService;
use App\Game\Services\BuildingService;
use App\Game\Services\ForgeService;
use App\Game\Services\MailService;
use App\Game\Services\MarchService;
use App\Game\Services\ResearchService;
use App\Game\Services\TroopService;
use Illuminate\Console\Command;

/** Safety net (CLAUDE.md §3.3): finishes timers of players who are not online. */
class FinishActions extends Command
{
    protected $signature = 'game:finish-actions';

    protected $description = 'Finish every city timer whose time has come';

    public function handle(
        BuildingService $buildings,
        TroopService $troops,
        ResearchService $research,
        ForgeService $forge,
        MarchService $marches,
        AllianceService $alliances,
        MailService $mail,
    ): int {
        $done = $buildings->finishAllDue()
            + $troops->finishAllDue()
            + $research->finishAllDue()
            + $forge->finishAllDue()
            + $marches->finishAllDue();
        $alliances->checkAllInactiveLeaders();
        $mail->pruneExpired();
        $this->info("Finished {$done} timer(s).");

        return self::SUCCESS;
    }
}
