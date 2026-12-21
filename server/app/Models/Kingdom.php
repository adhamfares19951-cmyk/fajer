<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Kingdom extends Model
{
    protected $fillable = ['name', 'slug', 'map_size', 'timezone', 'open_for_signup', 'player_count', 'opened_at'];

    protected function casts(): array
    {
        return [
            'map_size' => 'integer',
            'open_for_signup' => 'boolean',
            'player_count' => 'integer',
            'opened_at' => 'datetime',
        ];
    }

    /** @return HasMany<City, $this> */
    public function cities(): HasMany
    {
        return $this->hasMany(City::class);
    }
}
