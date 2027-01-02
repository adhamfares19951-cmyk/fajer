<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Support\Carbon;

/** A code that hands one reward bundle to many players (night 3, stage 6). */
class GiftCode extends Model
{
    protected $fillable = [
        'code',
        'reward',
        'max_uses',
        'uses',
        'starts_at',
        'ends_at',
        'active',
    ];

    protected function casts(): array
    {
        return [
            'reward' => 'array',
            'max_uses' => 'integer',
            'uses' => 'integer',
            'starts_at' => 'datetime',
            'ends_at' => 'datetime',
            'active' => 'boolean',
        ];
    }

    public function claims(): HasMany
    {
        return $this->hasMany(GiftCodeClaim::class);
    }

    /** Running now: active, started, not ended, and not used up. */
    public function isLive(?Carbon $now = null): bool
    {
        $now ??= now();

        if (! $this->active) {
            return false;
        }
        if ($this->starts_at !== null && $this->starts_at->isAfter($now)) {
            return false;
        }
        if ($this->ends_at !== null && $this->ends_at->isBefore($now)) {
            return false;
        }

        return $this->max_uses === 0 || $this->uses < $this->max_uses;
    }
}
