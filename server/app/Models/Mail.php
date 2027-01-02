<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Carbon;

class Mail extends Model
{
    public const CATEGORY_BATTLE = 'battle';

    public const CATEGORY_SCOUT = 'scout';

    public const CATEGORY_SYSTEM = 'system';

    protected $fillable = [
        'city_id',
        'category',
        'title',
        'title_key',
        'body',
        'body_key',
        'battle_report_id',
        'data',
        'attachments',
        'claimed_at',
        'read_at',
        'expires_at',
    ];

    protected function casts(): array
    {
        return [
            'data' => 'array',
            'attachments' => 'array',
            'claimed_at' => 'datetime',
            'read_at' => 'datetime',
            'starred_at' => 'datetime',
            'expires_at' => 'datetime',
        ];
    }

    /**
     * What the player still sees: a mail that has not expired, or a favourite of any age.
     *
     * @param  Builder<Mail>  $query
     */
    public function scopeVisible(Builder $query, Carbon $now): void
    {
        $query->where(fn (Builder $q) => $q->where('expires_at', '>', $now)->orWhereNotNull('starred_at'));
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }

    /** @return BelongsTo<BattleReport, $this> */
    public function battleReport(): BelongsTo
    {
        return $this->belongsTo(BattleReport::class);
    }

    public function hasAttachments(): bool
    {
        if (! is_array($this->attachments) || $this->attachments === []) {
            return false;
        }

        foreach ($this->attachments as $value) {
            if (is_array($value) && $value !== []) {
                foreach ($value as $v) {
                    if (is_array($v) || (is_numeric($v) && (int) $v > 0)) {
                        return true;
                    }
                }
            } elseif (is_numeric($value) && (int) $value > 0) {
                return true;
            }
        }

        return false;
    }

    public function isClaimable(): bool
    {
        return $this->claimed_at === null && $this->hasAttachments();
    }
}
