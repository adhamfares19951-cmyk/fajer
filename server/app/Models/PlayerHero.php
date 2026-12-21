<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class PlayerHero extends Model
{
    protected $fillable = ['city_id', 'hero_key', 'recruited', 'level', 'xp', 'stars', 'shards', 'status'];

    protected function casts(): array
    {
        return [
            'recruited' => 'boolean',
            'level' => 'integer',
            'xp' => 'integer',
            'stars' => 'integer',
            'shards' => 'integer',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
