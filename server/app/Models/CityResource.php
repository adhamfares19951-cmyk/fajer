<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * One resource of one city, stored lazily (CLAUDE.md §3.2).
 * Read the live value with ResourceService, never from `amount` directly.
 */
class CityResource extends Model
{
    protected $fillable = ['city_id', 'resource', 'amount', 'rate_per_hour', 'capacity', 'settled_at'];

    protected function casts(): array
    {
        return [
            'amount' => 'float',
            'rate_per_hour' => 'float',
            'capacity' => 'integer',
            'settled_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
