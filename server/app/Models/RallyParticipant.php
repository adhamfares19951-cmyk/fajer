<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class RallyParticipant extends Model
{
    public const STATUS_MARCHING_TO_LEADER = 'marching_to_leader';

    public const STATUS_ARRIVED = 'arrived';

    public const STATUS_MARCHING_TO_TARGET = 'marching_to_target';

    public const STATUS_RETURNING = 'returning';

    public const STATUS_DONE = 'done';

    public const STATUS_WITHDRAWN = 'withdrawn';

    public const STATUS_KICKED = 'kicked';

    public const STATUS_LATE_RETURNED = 'late_returned';

    public const ACTIVE_GATHERING_STATUSES = [
        self::STATUS_MARCHING_TO_LEADER,
        self::STATUS_ARRIVED,
    ];

    protected $fillable = [
        'rally_id',
        'city_id',
        'march_id',
        'is_leader',
        'status',
        'troops',
        'troops_count',
        'energy_spent',
        'energy_refunded_at',
        'joined_at',
        'arrives_at_leader',
    ];

    protected function casts(): array
    {
        return [
            'is_leader' => 'boolean',
            'troops' => 'array',
            'troops_count' => 'integer',
            'energy_spent' => 'integer',
            'energy_refunded_at' => 'datetime',
            'joined_at' => 'datetime',
            'arrives_at_leader' => 'datetime',
        ];
    }

    /** @return BelongsTo<Rally, $this> */
    public function rally(): BelongsTo
    {
        return $this->belongsTo(Rally::class);
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }

    /** @return BelongsTo<March, $this> */
    public function march(): BelongsTo
    {
        return $this->belongsTo(March::class);
    }
}
