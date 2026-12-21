<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class PlayerAchievement extends Model
{
    protected $fillable = ['city_id', 'achievement_key', 'unlocked_at', 'claimed_at'];

    protected function casts(): array
    {
        return [
            'unlocked_at' => 'datetime',
            'claimed_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
