<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Emir extends Model
{
    protected $fillable = [
        'city_id',
        'level',
        'xp',
        'energy',
        'energy_at',
        'stamina',
        'daily_chest_at',
        'starter_chest_claimed',
        'loadout_slots',
        'skills_reset_at',
    ];

    protected function casts(): array
    {
        return [
            'level' => 'integer',
            'xp' => 'integer',
            'energy' => 'integer',
            'energy_at' => 'datetime',
            'stamina' => 'integer',
            'daily_chest_at' => 'datetime',
            'starter_chest_claimed' => 'boolean',
            'loadout_slots' => 'integer',
            'skills_reset_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
