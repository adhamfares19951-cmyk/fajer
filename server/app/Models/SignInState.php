<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class SignInState extends Model
{
    protected $fillable = ['city_id', 'streak_day', 'last_claimed_day', 'total_days'];

    protected function casts(): array
    {
        return [
            'streak_day' => 'integer',
            'total_days' => 'integer',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
