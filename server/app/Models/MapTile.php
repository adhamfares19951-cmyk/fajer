<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** An occupied tile on a kingdom's map; empty tiles have no row (CLAUDE.md §11). */
class MapTile extends Model
{
    public const TYPE_CITY = 'city';

    public const TYPE_BIG_RAIDER_CAMP = 'big_raider_camp';

    protected $fillable = ['kingdom_id', 'x', 'y', 'type', 'level', 'owner_city_id', 'remaining', 'data'];

    protected function casts(): array
    {
        return [
            'x' => 'integer',
            'y' => 'integer',
            'level' => 'integer',
            'remaining' => 'integer',
            'data' => 'array',
        ];
    }

    /** @return BelongsTo<Kingdom, $this> */
    public function kingdom(): BelongsTo
    {
        return $this->belongsTo(Kingdom::class);
    }

    /** @return BelongsTo<City, $this> */
    public function ownerCity(): BelongsTo
    {
        return $this->belongsTo(City::class, 'owner_city_id');
    }
}
