<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class PlayerPet extends Model
{
    protected $fillable = [
        'city_id',
        'pet_key',
        'unlocked',
        'level',
        'shards',
        'active',
    ];

    protected function casts(): array
    {
        return [
            'unlocked' => 'boolean',
            'level' => 'integer',
            'shards' => 'integer',
            'active' => 'boolean',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
