<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\AllianceMessage;
use App\Models\City;
use App\Models\ContentReport;
use App\Models\PlayerBlock;
use App\Models\User;
use Illuminate\Support\Facades\DB;

/**
 * Milestone 15b — UGC profanity filter (Arabic + English) and player/alliance reporting.
 */
class ContentModerationService
{
    /** Normalize Arabic & English text to catch diacritic, tatweel, letter-variant, and leetspeak bypasses. */
    public function normalize(string $text): string
    {
        $s = mb_strtolower(trim($text), 'UTF-8');

        // Strip Arabic diacritics (tashkeel) and tatweel (kashida).
        $s = preg_replace('/[\x{064B}-\x{065F}\x{0670}\x{0640}]/u', '', $s) ?? $s;

        // Normalize common Arabic orthographic variants.
        $s = strtr($s, [
            'أ' => 'ا',
            'إ' => 'ا',
            'آ' => 'ا',
            'ٱ' => 'ا',
            'ى' => 'ي',
            'ة' => 'ه',
            'ؤ' => 'و',
            'ئ' => 'ي',
        ]);

        // Map common English leetspeak substitutions.
        $s = strtr($s, [
            '0' => 'o',
            '1' => 'i',
            '3' => 'e',
            '4' => 'a',
            '5' => 's',
            '7' => 't',
            '@' => 'a',
            '$' => 's',
            '!' => 'i',
        ]);

        // Replace punctuation/symbols with spaces and collapse whitespace.
        $s = preg_replace('/[^\p{L}\p{N}\s]+/u', ' ', $s) ?? $s;
        $s = preg_replace('/\s+/u', ' ', $s) ?? $s;

        return trim($s);
    }

    /** Returns true if $text contains any blocked Arabic or English term from config/game/moderation.php. */
    public function containsBlockedWord(?string $text): bool
    {
        if ($text === null || trim($text) === '') {
            return false;
        }

        $normalized = $this->normalize($text);
        if ($normalized === '') {
            return false;
        }

        $squashed = str_replace(' ', '', $normalized);
        $padded = ' '.$normalized.' ';

        $cfg = GameConfig::moderationConfig()['blocked_words'] ?? [];
        $words = array_merge($cfg['ar'] ?? [], $cfg['en'] ?? []);

        foreach ($words as $rawWord) {
            $word = $this->normalize((string) $rawWord);
            if ($word === '') {
                continue;
            }

            // Whole-word / phrase boundary check first.
            if (str_contains($padded, ' '.$word.' ')) {
                return true;
            }

            // For words >= 4 chars, also catch spaced-out or embedded obfuscation (e.g. "f u c k", "ك س م ك").
            $wordSquashed = str_replace(' ', '', $word);
            if (mb_strlen($wordSquashed, 'UTF-8') >= 4 && str_contains($squashed, $wordSquashed)) {
                return true;
            }
        }

        return false;
    }

    /** Throws GameRuleViolation('inappropriate_content') if $text fails the moderation filter. */
    public function assertClean(?string $text, string $field = 'text'): void
    {
        if ($this->containsBlockedWord($text)) {
            throw new GameRuleViolation(
                'inappropriate_content',
                "The {$field} contains inappropriate or prohibited language.",
            );
        }
    }

    /**
     * Chat-specific profanity check:
     * - Multi-word phrases and short (<4 char) blocked words match at word boundaries.
     * - Single-word blocked terms >= 4 chars match as substrings INSIDE a single token
     *   (and inside collapsed consecutive single-char tokens like "f u c k" or "و ش ر م و ط"),
     *   never crossing spaces between multi-char words.
     * - Per-token allowlist (config/game/moderation.php -> chat_allowed_words) exempts only that
     *   exact token, never the rest of the message.
     */
    public function containsBlockedWordForChat(?string $text): bool
    {
        if ($text === null || trim($text) === '') {
            return false;
        }

        $normalized = $this->normalize($text);
        if ($normalized === '') {
            return false;
        }

        $tokens = explode(' ', $normalized);
        $collapsed = [];
        $run = '';
        $runCount = 0;

        foreach ($tokens as $tok) {
            if (mb_strlen($tok, 'UTF-8') === 1) {
                $run .= $tok;
                $runCount++;
            } else {
                if ($runCount > 0) {
                    $collapsed[] = $run;
                    $run = '';
                    $runCount = 0;
                }
                $collapsed[] = $tok;
            }
        }
        if ($runCount > 0) {
            $collapsed[] = $run;
        }

        $padded = ' '.$normalized.' ';
        $collapsedPadded = ' '.implode(' ', $collapsed).' ';

        $modCfg = GameConfig::moderationConfig();
        $allowedRaw = array_merge(
            $modCfg['chat_allowed_words']['ar'] ?? [],
            $modCfg['chat_allowed_words']['en'] ?? [],
        );
        $allowedSet = [];
        foreach ($allowedRaw as $aw) {
            $normAllowed = $this->normalize((string) $aw);
            if ($normAllowed !== '') {
                $allowedSet[$normAllowed] = true;
            }
        }

        $words = array_merge(
            $modCfg['blocked_words']['ar'] ?? [],
            $modCfg['blocked_words']['en'] ?? [],
        );

        foreach ($words as $rawWord) {
            $word = $this->normalize((string) $rawWord);
            if ($word === '') {
                continue;
            }

            // Whole-word / phrase boundary match.
            if (str_contains($padded, ' '.$word.' ') || str_contains($collapsedPadded, ' '.$word.' ')) {
                return true;
            }

            $isMultiWord = str_contains($word, ' ');
            $wordNoSpace = str_replace(' ', '', $word);
            if ($isMultiWord) {
                // Phrase obfuscated as single letters (e.g. "ك س ا م ك").
                if (str_contains($collapsedPadded, ' '.$wordNoSpace.' ')) {
                    return true;
                }

                continue;
            }

            // Single-word blocked terms >= 4 chars: match inside individual tokens (never across spaces),
            // respecting the per-token allowlist.
            if (mb_strlen($word, 'UTF-8') >= 4) {
                foreach ($collapsed as $token) {
                    if (isset($allowedSet[$token])) {
                        continue;
                    }
                    if (str_contains($token, $word)) {
                        return true;
                    }
                }
            }
        }

        return false;
    }

    /** Throws GameRuleViolation('inappropriate_content') if a chat message fails the chat filter. */
    public function assertCleanChat(?string $text, string $field = 'message'): void
    {
        if ($this->containsBlockedWordForChat($text)) {
            throw new GameRuleViolation(
                'inappropriate_content',
                "The {$field} contains inappropriate or prohibited language.",
            );
        }
    }

    /** File a moderation report against a player (city_id) or an alliance (alliance_id). */
    public function submitReport(
        User $reporter,
        string $targetType,
        int $targetId,
        string $reason,
        ?string $details = null,
    ): ContentReport {
        $allowedReasons = GameConfig::moderationConfig()['report_reasons'] ?? ['other'];
        if (! in_array($reason, $allowedReasons, true)) {
            throw new GameRuleViolation('invalid_report_reason', 'Unknown report reason.');
        }

        if (! in_array($targetType, [
            ContentReport::TARGET_PLAYER,
            ContentReport::TARGET_ALLIANCE,
            ContentReport::TARGET_ALLIANCE_MESSAGE,
        ], true)) {
            throw new GameRuleViolation('invalid_report_target', 'Report target must be player, alliance, or alliance_message.');
        }

        return DB::transaction(function () use ($reporter, $targetType, $targetId, $reason, $details) {
            $snapshot = [];
            $storedDetails = $details !== null && trim($details) !== '' ? trim($details) : null;

            if ($targetType === ContentReport::TARGET_PLAYER) {
                $city = City::query()->with('user:id,name')->find($targetId);
                if ($city === null) {
                    throw new GameRuleViolation('target_not_found', 'Reported player/city not found.');
                }
                if ((int) $city->user_id === (int) $reporter->id) {
                    throw new GameRuleViolation('cannot_report_self', 'You cannot report your own city.');
                }
                $snapshot = [
                    'city_id' => $city->id,
                    'city_name' => $city->name,
                    'user_id' => $city->user_id,
                    'user_name' => $city->user?->name,
                ];
            } elseif ($targetType === ContentReport::TARGET_ALLIANCE) {
                $alliance = Alliance::query()->find($targetId);
                if ($alliance === null) {
                    throw new GameRuleViolation('target_not_found', 'Reported alliance not found.');
                }
                $snapshot = [
                    'alliance_id' => $alliance->id,
                    'name' => $alliance->name,
                    'tag' => $alliance->tag,
                    'description' => $alliance->description,
                ];
            } else {
                // Alliance message report: never trust client text; verify membership & visibility server-side.
                $storedDetails = null;
                $reporterCity = $reporter->cities()->orderBy('id')->first();
                $member = $reporterCity !== null
                    ? AllianceMember::query()->where('city_id', $reporterCity->id)->first()
                    : null;

                if ($member === null) {
                    throw new GameRuleViolation('not_in_alliance', 'You must be in an alliance to report a chat message.');
                }

                $message = AllianceMessage::query()->find($targetId);
                if ($message === null || (int) $message->alliance_id !== (int) $member->alliance_id) {
                    throw new GameRuleViolation('target_not_found', 'Reported message not found in your alliance.');
                }

                if ((int) $message->sender_user_id === (int) $reporter->id) {
                    throw new GameRuleViolation('cannot_report_self', 'You cannot report your own message.');
                }

                $retentionDays = max(1, (int) (GameConfig::chatConfig()['retention_days'] ?? 14));
                $retentionCutoff = now()->subDays($retentionDays);
                $joinedAt = $member->joined_at ?? $member->created_at ?? now();
                $visibleFrom = $joinedAt->greaterThan($retentionCutoff) ? $joinedAt : $retentionCutoff;

                if ($message->created_at === null || $message->created_at->lessThan($visibleFrom)) {
                    throw new GameRuleViolation('target_not_found', 'Reported message is not visible to you.');
                }

                $isBlocked = PlayerBlock::query()
                    ->where('user_id', $reporter->id)
                    ->where('blocked_user_id', $message->sender_user_id)
                    ->exists();

                if ($isBlocked) {
                    throw new GameRuleViolation('target_not_found', 'Reported message is not visible to you.');
                }

                $snapshot = [
                    'message_id' => (int) $message->id,
                    'alliance_id' => (int) $message->alliance_id,
                    'sender_user_id' => (int) $message->sender_user_id,
                    'sender_city_id' => (int) $message->sender_city_id,
                    'sender_name' => $message->sender_name,
                    'sender_rank' => (int) $message->sender_rank,
                    'body' => $message->body,
                    'sent_at' => $message->created_at->toIso8601String(),
                ];
            }

            $duplicate = ContentReport::query()
                ->where('reporter_user_id', $reporter->id)
                ->where('target_type', $targetType)
                ->where('target_id', $targetId)
                ->where('status', ContentReport::STATUS_OPEN)
                ->exists();

            if ($duplicate) {
                throw new GameRuleViolation('already_reported', 'You already have an open report for this target.');
            }

            return ContentReport::query()->create([
                'reporter_user_id' => $reporter->id,
                'target_type' => $targetType,
                'target_id' => $targetId,
                'target_snapshot' => $snapshot,
                'reason' => $reason,
                'details' => $storedDetails,
                'status' => ContentReport::STATUS_OPEN,
            ]);
        });
    }

    /** Moderator action: reset offending name and/or description for a report and mark it resolved. */
    public function resolveWithReset(ContentReport $report, bool $resetName, bool $resetDescription, ?string $note = null): ContentReport
    {
        if ($report->target_type === ContentReport::TARGET_ALLIANCE_MESSAGE) {
            throw new GameRuleViolation(
                'invalid_moderation_action',
                'Reset actions are not supported for alliance_message reports; use delete_message or dismiss.',
            );
        }

        $cfg = GameConfig::moderationConfig();

        return DB::transaction(function () use ($report, $resetName, $resetDescription, $note, $cfg) {
            $report = ContentReport::query()->lockForUpdate()->findOrFail($report->id);
            if ($report->target_type === ContentReport::TARGET_ALLIANCE_MESSAGE) {
                throw new GameRuleViolation(
                    'invalid_moderation_action',
                    'Reset actions are not supported for alliance_message reports; use delete_message or dismiss.',
                );
            }

            if ($report->target_type === ContentReport::TARGET_PLAYER) {
                $city = City::query()->lockForUpdate()->find($report->target_id);
                if ($city !== null && $resetName) {
                    $prefix = (string) ($cfg['default_city_name_prefix'] ?? 'مدينة الأندلس');
                    $city->name = "{$prefix} #{$city->id}";
                    $city->save();
                }
            } elseif ($report->target_type === ContentReport::TARGET_ALLIANCE) {
                $alliance = Alliance::query()->lockForUpdate()->find($report->target_id);
                if ($alliance !== null) {
                    if ($resetName) {
                        $prefix = (string) ($cfg['default_alliance_name_prefix'] ?? 'تحالف الأندلس');
                        $alliance->name = "{$prefix} #{$alliance->id}";
                    }
                    if ($resetDescription) {
                        $alliance->description = null;
                    }
                    $alliance->save();
                }
            }

            $action = match (true) {
                $resetName && $resetDescription => 'reset_both',
                $resetName => 'reset_name',
                $resetDescription => 'reset_description',
                default => 'resolved',
            };

            $report->status = ContentReport::STATUS_RESOLVED;
            $report->moderator_action = $action;
            $report->moderator_note = $note !== null && trim($note) !== '' ? trim($note) : null;
            $report->resolved_at = now();
            $report->save();

            return $report;
        });
    }

    /** Moderator action: delete a reported alliance chat message while preserving its report snapshot. */
    public function resolveDeleteMessage(ContentReport $report, ?string $note = null): ContentReport
    {
        if ($report->target_type !== ContentReport::TARGET_ALLIANCE_MESSAGE) {
            throw new GameRuleViolation(
                'invalid_moderation_action',
                'delete_message can only be used on alliance_message reports.',
            );
        }

        return DB::transaction(function () use ($report, $note) {
            $report = ContentReport::query()->lockForUpdate()->findOrFail($report->id);
            AllianceMessage::query()->whereKey($report->target_id)->delete();

            $report->status = ContentReport::STATUS_RESOLVED;
            $report->moderator_action = 'delete_message';
            $report->moderator_note = $note !== null && trim($note) !== '' ? trim($note) : null;
            $report->resolved_at = now();
            $report->save();

            return $report;
        });
    }

    /** Moderator action: dismiss a report without altering target content. */
    public function dismissReport(ContentReport $report, ?string $note = null): ContentReport
    {
        $report->status = ContentReport::STATUS_DISMISSED;
        $report->moderator_action = 'dismissed';
        $report->moderator_note = $note !== null && trim($note) !== '' ? trim($note) : null;
        $report->resolved_at = now();
        $report->save();

        return $report;
    }
}
