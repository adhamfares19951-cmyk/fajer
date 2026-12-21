<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class DailyState extends Model
{
    protected $fillable = [
        'city_id',
        'day',
        'progress',
        'claimed_chests',
        'race_points',
        'race_claimed',
        'seasonal_claimed',
    ];

    protected function casts(): array
    {
        return [
            'progress' => 'array',
            'claimed_chests' => 'array',
            'race_points' => 'integer',
            'race_claimed' => 'array',
            'seasonal_claimed' => 'array',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
