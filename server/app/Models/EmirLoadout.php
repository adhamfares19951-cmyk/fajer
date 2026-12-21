<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class EmirLoadout extends Model
{
    protected $fillable = ['city_id', 'slot_index', 'name', 'slots'];

    protected function casts(): array
    {
        return [
            'slot_index' => 'integer',
            'slots' => 'array',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
