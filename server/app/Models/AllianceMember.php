<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class AllianceMember extends Model
{
    public const RANK_R1 = 1;

    public const RANK_R2 = 2;

    public const RANK_R3 = 3;

    public const RANK_R4 = 4;

    public const RANK_R5 = 5;

    protected $fillable = [
        'alliance_id',
        'city_id',
        'rank',
        'honor_points',
        'help_honor_today',
        'help_honor_day',
        'total_donated',
        'donations_today',
        'donations_day',
        'weekly_shard_buys',
        'weekly_shard_week',
        'weekly_shop_buys',
        'last_active_at',
        'joined_at',
    ];

    protected function casts(): array
    {
        return [
            'rank' => 'integer',
            'honor_points' => 'integer',
            'help_honor_today' => 'integer',
            'total_donated' => 'integer',
            'donations_today' => 'integer',
            'weekly_shard_buys' => 'integer',
            'weekly_shop_buys' => 'array',
            'last_active_at' => 'datetime',
            'joined_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<Alliance, $this> */
    public function alliance(): BelongsTo
    {
        return $this->belongsTo(Alliance::class);
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
