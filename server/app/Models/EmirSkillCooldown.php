<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class EmirSkillCooldown extends Model
{
    protected $fillable = ['city_id', 'skill_key', 'active_until', 'ready_at'];

    protected function casts(): array
    {
        return [
            'active_until' => 'datetime',
            'ready_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
