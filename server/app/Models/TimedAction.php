<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** Every timer in the game (CLAUDE.md §3.3). Used from milestone 2. */
class TimedAction extends Model
{
    public const STATUS_PENDING = 'pending';

    public const STATUS_DONE = 'done';

    public const STATUS_CANCELLED = 'cancelled';

    protected $fillable = ['city_id', 'type', 'payload', 'bonus_snapshot', 'started_at', 'finishes_at', 'status', 'lock_version'];

    protected function casts(): array
    {
        return [
            'payload' => 'array',
            'bonus_snapshot' => 'array',
            'started_at' => 'datetime',
            'finishes_at' => 'datetime',
            'lock_version' => 'integer',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
