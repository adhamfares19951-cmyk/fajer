<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\HeroRecruitState;
use App\Models\Mail;
use App\Models\UserWallet;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Player mailbox: battle reports, scout reports, and system letters with attachments & expiry.
 */
class MailService
{
    public function __construct(
        private readonly ResourceService $resources,
        private readonly EmirService $emir,
        private readonly GemService $gems,
        private readonly HeroService $heroes,
    ) {}

    /**
     * Read-only unread count for badges (must never write to DB — see QuickWinsTest).
     */
    public function unreadCount(City $city, ?Carbon $now = null): int
    {
        $now ??= now();

        return Mail::query()
            ->where('city_id', $city->id)
            ->whereNull('read_at')
            ->where('expires_at', '>', $now)
            ->count();
    }

    /**
     * Unread breakdown per category (read-only).
     *
     * @return array{total: int, battle: int, scout: int, system: int}
     */
    public function unreadBreakdown(City $city, ?Carbon $now = null): array
    {
        $now ??= now();
        $rows = Mail::query()
            ->selectRaw('category, COUNT(*) as cnt')
            ->where('city_id', $city->id)
            ->whereNull('read_at')
            ->where('expires_at', '>', $now)
            ->groupBy('category')
            ->pluck('cnt', 'category');

        $battle = (int) ($rows[Mail::CATEGORY_BATTLE] ?? 0);
        $scout = (int) ($rows[Mail::CATEGORY_SCOUT] ?? 0);
        $system = (int) ($rows[Mail::CATEGORY_SYSTEM] ?? 0);

        return [
            'total' => $battle + $scout + $system,
            'battle' => $battle,
            'scout' => $scout,
            'system' => $system,
        ];
    }

    /**
     * List unexpired mails for $city, pruning expired entries first.
     * With $battleReportId only this city's mail of that battle is returned, even when it is
     * older than the newest `list_limit` mails.
     *
     * @return array<string, mixed>
     */
    public function listFor(City $city, ?string $category = null, ?Carbon $now = null, ?int $battleReportId = null): array
    {
        $now ??= now();
        $cfg = GameConfig::mailConfig();

        // Lazy expiry cleanup for this city only.
        Mail::query()
            ->where('city_id', $city->id)
            ->where('expires_at', '<=', $now)
            ->delete();

        $query = Mail::query()
            ->where('city_id', $city->id)
            ->where('expires_at', '>', $now)
            ->orderByDesc('id');

        if ($category !== null && in_array($category, $cfg['categories'], true)) {
            $query->where('category', $category);
        }

        if ($battleReportId !== null) {
            $query->where('battle_report_id', $battleReportId);
        }

        $mails = $query->limit((int) ($cfg['list_limit'] ?? 50))->get();

        $unclaimedCount = Mail::query()
            ->where('city_id', $city->id)
            ->where('expires_at', '>', $now)
            ->whereNull('claimed_at')
            ->whereNotNull('attachments')
            ->get()
            ->filter(fn (Mail $m) => $m->hasAttachments())
            ->count();

        return [
            'mails' => $mails->map(fn (Mail $m) => $this->present($m))->values()->all(),
            'unread' => $this->unreadBreakdown($city, $now),
            'unclaimed_count' => $unclaimedCount,
        ];
    }

    /**
     * Deliver a battle report mail to one participant (attacker or defender).
     *
     * @param  array<string, mixed>  $meta
     */
    public function sendBattleMail(
        City $recipient,
        BattleReport $report,
        string $side,
        array $meta = [],
    ): Mail {
        $outcome = match ($report->winner) {
            'draw' => 'draw',
            $side => 'victory',
            default => 'defeat',
        };

        $opponent = $meta['opponent']
            ?? ($side === 'defender' ? $report->attackerCity?->name : ($report->defenderCity?->name ?? $report->target_label));

        $payload = [
            'battle_report_id' => $report->id,
            'mode' => $report->mode,
            'target_label' => $report->target_label,
            'winner' => $report->winner,
            'side' => $side,
            'outcome' => $outcome,
            'opponent' => $opponent,
            'attacker_name' => $meta['attacker_name'] ?? $report->attackerCity?->name,
            'defender_name' => $meta['defender_name'] ?? ($report->defenderCity?->name ?? $report->target_label),
            'attacker_coords' => $meta['attacker_coords'] ?? ($report->attackerCity ? ['x' => $report->attackerCity->x, 'y' => $report->attackerCity->y] : null),
            'defender_coords' => $meta['defender_coords'] ?? ($report->defenderCity ? ['x' => $report->defenderCity->x, 'y' => $report->defenderCity->y] : null),
            'attacker_hero_key' => $meta['attacker_hero_key'] ?? ($report->result['attacker_hero_key'] ?? null),
            'defender_hero_key' => $meta['defender_hero_key'] ?? ($report->result['defender_hero_key'] ?? null),
            'attacker' => $report->result['attacker'] ?? [],
            'defender' => $report->result['defender'] ?? [],
            'loot' => $report->result['loot'] ?? [],
            'materials_loot' => $report->result['materials_loot'] ?? [],
            'gems_loot' => $report->result['gems_loot'] ?? [],
            'xp_gained' => (int) ($report->result['xp_gained'] ?? 0),
            'reasons' => $report->result['reasons'] ?? [],
            'round_log' => $report->round_log ?? [],
        ];
        if (isset($meta['ally_reinforcement'])) {
            $payload['ally_reinforcement'] = $meta['ally_reinforcement'];
        }
        if ($side === 'defender' && isset($meta['defense_line'])) {
            $payload['defense_line'] = $meta['defense_line'];
        }
        if (isset($meta['rally_participant'])) {
            $payload['rally_participant'] = $meta['rally_participant'];
        }
        if (isset($meta['rally_id'])) {
            $payload['rally_id'] = $meta['rally_id'];
        }

        $mail = Mail::create([
            'city_id' => $recipient->id,
            'category' => Mail::CATEGORY_BATTLE,
            'title' => (string) ($opponent ?? $report->target_label),
            'title_key' => "mail_battle_{$outcome}",
            'battle_report_id' => $report->id,
            'data' => $payload,
            'expires_at' => $this->expiresAt(Mail::CATEGORY_BATTLE),
        ]);

        $this->trimCategory($recipient->id, Mail::CATEGORY_BATTLE);

        return $mail;
    }

    /**
     * Save a scout report to the player's Scout mailbox tab.
     *
     * @param  array<string, mixed>  $scoutReport
     */
    public function sendScoutMail(City $recipient, array $scoutReport): Mail
    {
        $mail = Mail::create([
            'city_id' => $recipient->id,
            'category' => Mail::CATEGORY_SCOUT,
            'title' => (string) ($scoutReport['city_name'] ?? ''),
            'title_key' => 'mail_scout_title',
            'data' => $scoutReport,
            'expires_at' => $this->expiresAt(Mail::CATEGORY_SCOUT),
        ]);

        $this->trimCategory($recipient->id, Mail::CATEGORY_SCOUT);

        return $mail;
    }

    /**
     * Send a system message (optionally carrying claimable attachments).
     *
     * @param  array<string, mixed>|null  $attachments
     * @param  array<string, mixed>  $data
     */
    public function sendSystemMail(
        City $recipient,
        string $title,
        ?string $body = null,
        ?array $attachments = null,
        ?string $titleKey = null,
        ?string $bodyKey = null,
        array $data = [],
    ): Mail {
        $mail = Mail::create([
            'city_id' => $recipient->id,
            'category' => Mail::CATEGORY_SYSTEM,
            'title' => $title,
            'title_key' => $titleKey,
            'body' => $body,
            'body_key' => $bodyKey,
            'data' => $data === [] ? null : $data,
            'attachments' => $attachments,
            'expires_at' => $this->expiresAt(Mail::CATEGORY_SYSTEM),
        ]);

        $this->trimCategory($recipient->id, Mail::CATEGORY_SYSTEM);

        return $mail;
    }

    /** Send the configured welcome letter with starter gifts when a city is founded. */
    public function sendWelcomeMail(City $city): ?Mail
    {
        $cfg = GameConfig::mailConfig()['welcome_mail'] ?? [];
        if (! ($cfg['enabled'] ?? false)) {
            return null;
        }

        return $this->sendSystemMail(
            $city,
            title: '',
            body: null,
            attachments: $cfg['attachments'] ?? null,
            titleKey: (string) ($cfg['title_key'] ?? 'mail_welcome_title'),
            bodyKey: (string) ($cfg['body_key'] ?? 'mail_welcome_body'),
        );
    }

    public function markRead(City $city, Mail $mail): Mail
    {
        $this->assertOwned($city, $mail);

        if ($mail->read_at === null) {
            $mail->read_at = now();
            $mail->save();
        }

        return $mail;
    }

    public function markAllRead(City $city, ?string $category = null): int
    {
        $now = now();
        $query = Mail::query()
            ->where('city_id', $city->id)
            ->whereNull('read_at')
            ->where('expires_at', '>', $now);

        $categories = GameConfig::mailConfig()['categories'];
        if ($category !== null && in_array($category, $categories, true)) {
            $query->where('category', $category);
        }

        return $query->update(['read_at' => $now]);
    }

    public function delete(City $city, Mail $mail): void
    {
        $this->assertOwned($city, $mail);
        $mail->delete();
    }

    /**
     * Atomically claim attachments from a single mail.
     *
     * @return array<string, mixed>
     */
    public function claim(City $city, Mail $mail): array
    {
        $this->assertOwned($city, $mail);

        return DB::transaction(function () use ($city, $mail) {
            // Same lock order as claimAll(): the city first, then its mail, so the two can never deadlock.
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $locked = Mail::query()->lockForUpdate()->findOrFail($mail->id);
            $this->assertOwned($city, $locked);

            if ($locked->expires_at->isPast()) {
                throw new GameRuleViolation('mail_expired', 'This mail has expired.');
            }
            if (! $locked->hasAttachments()) {
                throw new GameRuleViolation('no_attachments', 'This mail has no attachments.');
            }
            if ($locked->claimed_at !== null) {
                throw new GameRuleViolation('already_claimed', 'Attachments were already claimed.');
            }

            $now = now();
            $granted = $this->grantAttachments($city, $locked->attachments ?? [], "mail:{$locked->id}");

            $locked->claimed_at = $now;
            $locked->read_at ??= $now;
            $locked->save();

            return $granted;
        });
    }

    /**
     * Atomically claim all unexpired unclaimed mail attachments for $city (optionally in one category).
     *
     * @return array{claimed_count: int, reward: array<string, mixed>}
     */
    public function claimAll(City $city, ?string $category = null): array
    {
        return DB::transaction(function () use ($city, $category) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $now = now();

            $query = Mail::query()
                ->where('city_id', $city->id)
                ->whereNull('claimed_at')
                ->whereNotNull('attachments')
                ->where('expires_at', '>', $now)
                ->orderBy('id')
                ->lockForUpdate();

            $categories = GameConfig::mailConfig()['categories'];
            if ($category !== null && in_array($category, $categories, true)) {
                $query->where('category', $category);
            }

            $mails = $query->get()->filter(fn (Mail $m) => $m->hasAttachments());
            $combined = [];
            $claimedCount = 0;

            foreach ($mails as $mail) {
                $granted = $this->grantAttachments($city, $mail->attachments ?? [], "mail:{$mail->id}");
                $combined = $this->mergeRewards($combined, $granted);
                $mail->claimed_at = $now;
                $mail->read_at ??= $now;
                $mail->save();
                $claimedCount++;
            }

            return [
                'claimed_count' => $claimedCount,
                'reward' => $combined,
            ];
        });
    }

    /** Global cleanup of expired mails (invoked by game:finish-actions). */
    public function pruneExpired(?Carbon $now = null): int
    {
        $now ??= now();

        return Mail::query()->where('expires_at', '<=', $now)->delete();
    }

    /** @return array<string, mixed> */
    public function present(Mail $mail): array
    {
        return [
            'id' => $mail->id,
            'category' => $mail->category,
            'title' => $mail->title,
            'title_key' => $mail->title_key,
            'body' => $mail->body,
            'body_key' => $mail->body_key,
            'battle_report_id' => $mail->battle_report_id,
            'data' => $mail->data ?? (object) [],
            'attachments' => $mail->hasAttachments() ? $mail->attachments : null,
            'has_attachments' => $mail->hasAttachments(),
            'claimed_at' => $mail->claimed_at?->toIso8601String(),
            'read_at' => $mail->read_at?->toIso8601String(),
            'expires_at' => $mail->expires_at->toIso8601String(),
            'created_at' => $mail->created_at?->toIso8601String(),
        ];
    }

    private function assertOwned(City $city, Mail $mail): void
    {
        if ((int) $mail->city_id !== (int) $city->id) {
            throw new GameRuleViolation('mail_not_found', 'Mail not found.');
        }
    }

    private function expiresAt(string $category): Carbon
    {
        $days = (int) (GameConfig::mailConfig()['retention_days'][$category] ?? 14);

        return now()->addDays(max(1, $days));
    }

    private function trimCategory(int $cityId, string $category): void
    {
        $max = (int) (GameConfig::mailConfig()['max_per_category'] ?? 100);
        if ($max <= 0) {
            return;
        }

        $excessIds = Mail::query()
            ->where('city_id', $cityId)
            ->where('category', $category)
            ->orderByDesc('id')
            ->skip($max)
            ->take(50)
            ->pluck('id');

        if ($excessIds->isNotEmpty()) {
            Mail::query()->whereIn('id', $excessIds)->delete();
        }
    }

    /**
     * Grant structured attachments through existing core services (never duplicating rules).
     *
     * @param  array<string, mixed>  $attachments
     * @return array<string, mixed>
     */
    private function grantAttachments(City $city, array $attachments, string $reason): array
    {
        $granted = [];

        foreach ($attachments['resources'] ?? [] as $res => $amount) {
            $amt = (int) $amount;
            if ($amt > 0 && in_array((string) $res, GameConfig::resourceTypes(), true)) {
                $this->resources->change($city, (string) $res, $amt, $reason);
                $granted['resources'][(string) $res] = ($granted['resources'][(string) $res] ?? 0) + $amt;
            }
        }

        $gold = (int) ($attachments['gold'] ?? 0);
        if ($gold > 0) {
            $wallet = UserWallet::query()->where('user_id', $city->user_id)->lockForUpdate()->firstOrFail();
            $wallet->increment('gold', $gold);
            $granted['gold'] = $gold;
        }

        $universal = (int) ($attachments['universal_shards'] ?? 0);
        if ($universal > 0) {
            $state = HeroRecruitState::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                [
                    'advanced_pity' => 0,
                    'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                    'summon_seals' => (int) (GameConfig::heroesConfig()['starting_summon_seals'] ?? 5),
                ],
            );
            $state->increment('universal_shards', $universal);
            $granted['universal_shards'] = $universal;
        }

        $seals = (int) ($attachments['summon_seals'] ?? 0);
        if ($seals > 0) {
            $this->heroes->grantSummonSeals($city, $seals);
            $granted['summon_seals'] = $seals;
        }

        if (is_array($attachments['materials'] ?? null)) {
            $mats = [];
            foreach ($attachments['materials'] as $m) {
                $key = (string) ($m['material_key'] ?? '');
                $qual = (string) ($m['quality'] ?? 'grey');
                $qty = (int) ($m['quantity'] ?? 1);
                if ($key !== '' && $qty > 0) {
                    $this->emir->grantMaterial($city, $key, $qual, $qty);
                    $mats[] = ['material_key' => $key, 'quality' => $qual, 'quantity' => $qty];
                }
            }
            if ($mats !== []) {
                $granted['materials'] = $mats;
            }
        }

        if (is_array($attachments['gems'] ?? null)) {
            $gems = [];
            foreach ($attachments['gems'] as $g) {
                $key = (string) ($g['gem_key'] ?? '');
                $grade = (int) ($g['grade'] ?? 1);
                $qty = (int) ($g['quantity'] ?? 1);
                if ($key !== '' && $qty > 0) {
                    $this->gems->grantGem($city, $key, $grade, $qty);
                    $gems[] = ['gem_key' => $key, 'grade' => $grade, 'quantity' => $qty];
                }
            }
            if ($gems !== []) {
                $granted['gems'] = $gems;
            }
        }

        return $granted;
    }

    /**
     * @param  array<string, mixed>  $base
     * @param  array<string, mixed>  $added
     * @return array<string, mixed>
     */
    private function mergeRewards(array $base, array $added): array
    {
        foreach ($added['resources'] ?? [] as $res => $amt) {
            $base['resources'][$res] = (int) ($base['resources'][$res] ?? 0) + (int) $amt;
        }
        foreach (['gold', 'universal_shards', 'summon_seals'] as $scalar) {
            if (isset($added[$scalar])) {
                $base[$scalar] = (int) ($base[$scalar] ?? 0) + (int) $added[$scalar];
            }
        }
        foreach (['materials', 'gems'] as $listKey) {
            if (isset($added[$listKey]) && is_array($added[$listKey])) {
                $base[$listKey] = array_merge($base[$listKey] ?? [], $added[$listKey]);
            }
        }

        return $base;
    }
}
