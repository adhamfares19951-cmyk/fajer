<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class CityPetState extends Model
{
    protected $fillable = [
        'city_id',
        'pet_food',
        'hunt_tokens',
        'total_hunt_points',
        'weekly_hunt_points',
        'weekly_hunt_week',
    ];

    protected function casts(): array
    {
        return [
            'pet_food' => 'integer',
            'hunt_tokens' => 'integer',
            'total_hunt_points' => 'integer',
            'weekly_hunt_points' => 'integer',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
