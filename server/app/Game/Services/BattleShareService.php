<?php

namespace App\Game\Services;

use App\Game\Exceptions\GameRuleViolation;
use App\Models\AllianceMessage;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\Mail;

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
        $already = AllianceMessage::query()
            ->where('alliance_id', $allianceId)
            ->where('client_message_id', $clientId)
            ->exists();
        if ($already) {
            throw new GameRuleViolation('report_already_shared', 'This report is already in the alliance chat.');
        }

        $perHour = (int) (config('game.social.mail_share_per_hour') ?? 5);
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
        $attackerLosses = (int) ($result['attacker']['losses'] ?? 0);
        $defenderLosses = (int) ($result['defender']['losses'] ?? 0);
        $winner = (string) $report->winner;

        $body = sprintf(
            '%s ضد %s — الفوز لـ%s. خسائر: %d مقابل %d.',
            $attackerName,
            $defenderName,
            $winner === 'attacker' ? $attackerName : $defenderName,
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
                'attacker_losses' => $attackerLosses,
                'defender_losses' => $defenderLosses,
            ],
            'created_at' => now(),
        ]);

        return $this->chat->presentMessage($message, $city);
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

        return [
            'battle_report_id' => (int) $report->id,
            'mode' => $report->mode,
            'winner' => $report->winner,
            'target_label' => $report->target_label,
            'result' => $report->result,
            'created_at' => $report->created_at?->toIso8601String(),
        ];
    }
}
