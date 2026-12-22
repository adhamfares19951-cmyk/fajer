<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class HuntRun extends Model
{
    public const STATUS_OPEN = 'open';

    public const STATUS_COMPLETED = 'completed';

    protected $fillable = [
        'city_id',
        'day',
        'seed',
        'target_count',
        'arrows_used',
        'hits',
        'bullseyes',
        'points',
        'rewards',
        'status',
        'completed_at',
    ];

    protected function casts(): array
    {
        return [
            'seed' => 'integer',
            'target_count' => 'integer',
            'arrows_used' => 'integer',
            'hits' => 'integer',
            'bullseyes' => 'integer',
            'points' => 'integer',
            'rewards' => 'array',
            'completed_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
