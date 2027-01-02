<?php

namespace App\Game\Services;

use App\Game\Exceptions\GameRuleViolation;
use App\Models\AllianceMessage;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\Mail;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;

/**
 * Night 3 / stage 2: share one battle report with the viewer's alliance.
 *
 * The report travels as a structured chat message. Only alliance members can open it, only while
 * the message still exists, and only the report that was shared. The same report is shared once,
 * and a player can share at most a few per hour.
 */
class BattleShareService
{
    public function __construct(private readonly AllianceChatService $chat) {}

    /** @return array<string, mixed> */
    public function shareToAlliance(City $city, Mail $mail): array
    {
        if ((int) $mail->city_id !== (int) $city->id) {
            throw new GameRuleViolation('mail_not_yours', 'That mail is not yours.');
        }

        if ($mail->battle_report_id === null) {
            throw new GameRuleViolation('mail_not_a_report', 'This mail has no battle report to share.');
        }

        $allianceId = (int) ($city->alliance_id ?? 0);
        if ($allianceId === 0) {
            throw new GameRuleViolation('no_alliance', 'Join an alliance first.');
        }

        $report = BattleReport::query()->find($mail->battle_report_id);
        if ($report === null) {
            throw new GameRuleViolation('report_gone', 'That battle report is no longer available.');
        }

        $clientId = 'battle_report_share_'.$report->id;
        $perHour = (int) (config('game.social.mail_share_per_hour') ?? 5);

        try {
            return $this->postShare($city, $allianceId, $report, $this->sideOf($mail, $report), $clientId, $perHour);
        } catch (QueryException $e) {
            // The unique index on (sender_user_id, client_message_id) is the last line of defence:
            // if two taps still met there, the loser gets the same clean answer, never a 500.
            if ($this->isUniqueViolation($e)) {
                throw new GameRuleViolation('report_already_shared', 'This report is already in the alliance chat.');
            }

            throw $e;
        }
    }

    /**
     * The check and the insert, under the city lock, in one transaction.
     *
     * @return array<string, mixed>
     */
    private function postShare(City $city, int $allianceId, BattleReport $report, string $side, string $clientId, int $perHour): array
    {
        return DB::transaction(function () use ($city, $allianceId, $report, $side, $clientId, $perHour) {
            // The city row first: every other service that reads a city and then writes its state
            // takes this row first, so two taps of this button queue instead of racing.
            City::query()->lockForUpdate()->findOrFail($city->id);

            $already = AllianceMessage::query()
                ->where('alliance_id', $allianceId)
                ->where('client_message_id', $clientId)
                ->exists();
            if ($already) {
                throw new GameRuleViolation('report_already_shared', 'This report is already in the alliance chat.');
            }

            $recent = AllianceMessage::query()
                ->where('sender_city_id', $city->id)
                ->where('type', 'battle_report_share')
                ->where('created_at', '>=', now()->subHour())
                ->count();
            if ($recent >= $perHour) {
                throw new GameRuleViolation('share_rate_limited', 'Too many shares. Try again later.');
            }

            $attackerName = (string) (City::query()->whereKey($report->attacker_city_id)->value('name') ?? '—');
            $defenderName = $report->defender_city_id === null
                ? (string) ($report->target_label ?? '—')
                : (string) (City::query()->whereKey($report->defender_city_id)->value('name') ?? '—');
            $result = (array) ($report->result ?? []);
            $attackerLosses = $this->lossesOf($result['attacker'] ?? []);
            $defenderLosses = $this->lossesOf($result['defender'] ?? []);
            $winner = (string) $report->winner;

            $body = sprintf(
                '%s ضد %s — %s. خسائر: %d مقابل %d.',
                $attackerName,
                $defenderName,
                match ($winner) {
                    'attacker' => 'الفوز لـ'.$attackerName,
                    'defender' => 'الفوز لـ'.$defenderName,
                    default => 'تعادل',
                },
                $attackerLosses,
                $defenderLosses,
            );

            $message = AllianceMessage::query()->create([
                'alliance_id' => $allianceId,
                'sender_user_id' => $city->user_id,
                'sender_city_id' => $city->id,
                'client_message_id' => $clientId,
                'sender_name' => $city->name,
                'sender_rank' => (int) ($city->alliance_rank ?? 1),
                'type' => 'battle_report_share',
                'body' => $body,
                'meta' => [
                    'battle_report_id' => (int) $report->id,
                    'attacker_name' => $attackerName,
                    'defender_name' => $defenderName,
                    'winner' => $winner,
                    'side' => $side,
                    'attacker_losses' => $attackerLosses,
                    'defender_losses' => $defenderLosses,
                ],
                'created_at' => now(),
            ]);

            return $this->chat->presentMessage($message, $city);
        });
    }

    /**
     * The side the sharer fought on. Their own mail says it, which also covers rally members and
     * reinforcing allies, whose city is not on the report itself.
     */
    private function sideOf(Mail $mail, BattleReport $report): string
    {
        $side = ((array) $mail->data)['side'] ?? null;
        if (in_array($side, ['attacker', 'defender'], true)) {
            return $side;
        }

        return $this->sideOfCity((int) $mail->city_id, $report);
    }

    private function sideOfCity(int $cityId, BattleReport $report): string
    {
        return $report->defender_city_id !== null && $cityId === (int) $report->defender_city_id
            ? 'defender'
            : 'attacker';
    }

    /** @param  array<string, mixed>  $army  one side of BattleSimulator's result */
    private function lossesOf(array $army): int
    {
        return (int) ($army['dead_total'] ?? 0) + (int) ($army['wounded_total'] ?? 0);
    }

    /** A duplicate key on MySQL or PostgreSQL, however the driver reports it. */
    private function isUniqueViolation(QueryException $e): bool
    {
        return in_array((string) $e->getCode(), ['23000', '23505'], true)
            || str_contains($e->getMessage(), 'Duplicate entry')
            || str_contains($e->getMessage(), 'duplicate key value');
    }

    /**
     * The report behind a shared message, for an alliance member only.
     *
     * @return array<string, mixed>
     */
    public function reportFor(City $viewer, AllianceMessage $message): array
    {
        if ((int) $message->alliance_id !== (int) ($viewer->alliance_id ?? 0) || (int) ($viewer->alliance_id ?? 0) === 0) {
            throw new GameRuleViolation('message_not_in_alliance', 'That message is not in your alliance.');
        }

        if ((string) $message->type !== 'battle_report_share') {
            throw new GameRuleViolation('not_a_share', 'That message does not carry a report.');
        }

        $reportId = (int) (((array) $message->meta)['battle_report_id'] ?? 0);
        $report = $reportId > 0 ? BattleReport::query()->find($reportId) : null;

        if ($report === null) {
            throw new GameRuleViolation('report_gone', 'That battle report is no longer available.');
        }

        // The app opens this with the same battle report screen a mail uses, so the answer is
        // shaped like a battle mail. Formations and heroes of the other side are not added here:
        // the payload carries exactly what the report itself already holds.
        $attackerName = (string) (City::query()->whereKey($report->attacker_city_id)->value('name') ?? '—');
        $defenderName = $report->defender_city_id === null
            ? (string) ($report->target_label ?? '—')
            : (string) (City::query()->whereKey($report->defender_city_id)->value('name') ?? '—');
        $winner = (string) $report->winner;

        // Shown from the sharer's side: their victory, their opponent.
        $side = (string) (((array) $message->meta)['side'] ?? $this->sideOfCity((int) $message->sender_city_id, $report));
        $outcome = match ($winner) {
            'draw' => 'draw',
            $side => 'victory',
            default => 'defeat',
        };
        $opponent = $side === 'defender' ? $attackerName : $defenderName;

        return [
            'id' => 0,
            'category' => 'battle',
            'title' => $opponent,
            'title_key' => "mail_battle_{$outcome}",
            'battle_report_id' => (int) $report->id,
            'has_attachments' => false,
            'read_at' => null,
            'starred_at' => null,
            'expires_at' => null,
            'created_at' => $report->created_at?->toIso8601String(),
            'data' => [
                'battle_report_id' => (int) $report->id,
                'mode' => $report->mode,
                'target_label' => $report->target_label,
                'winner' => $winner,
                'side' => $side,
                'outcome' => $outcome,
                'opponent' => $opponent,
                'attacker_name' => $attackerName,
                'defender_name' => $defenderName,
                'attacker' => (array) ($report->result['attacker'] ?? []),
                'defender' => (array) ($report->result['defender'] ?? []),
                'loot' => (array) ($report->result['loot'] ?? []),
                'reasons' => (array) ($report->result['reasons'] ?? []),
                'round_log' => $report->round_log ?? [],
            ],
        ];
    }
}
