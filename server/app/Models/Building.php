<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Building extends Model
{
    /** Plot value for buildings inside the wall. */
    public const INSIDE_WALL = 0;

    protected $fillable = ['city_id', 'type', 'plot', 'level'];

    protected function casts(): array
    {
        return [
            'plot' => 'integer',
            'level' => 'integer',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
