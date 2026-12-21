<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Gem extends Model
{
    protected $fillable = ['city_id', 'gem_key', 'grade', 'quantity'];

    protected function casts(): array
    {
        return [
            'grade' => 'integer',
            'quantity' => 'integer',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
