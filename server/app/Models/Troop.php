<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Troop extends Model
{
    protected $fillable = ['city_id', 'type', 'tier', 'count', 'wounded'];

    protected function casts(): array
    {
        return [
            'tier' => 'integer',
            'count' => 'integer',
            'wounded' => 'integer',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
