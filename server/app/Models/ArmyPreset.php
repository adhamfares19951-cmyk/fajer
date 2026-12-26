<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class ArmyPreset extends Model
{
    protected $fillable = [
        'city_id',
        'slot',
        'name',
        'troops',
    ];

    protected function casts(): array
    {
        return [
            'slot' => 'integer',
            'troops' => 'array',
        ];
    }

    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
