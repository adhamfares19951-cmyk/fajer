<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class TutorialState extends Model
{
    protected $fillable = [
        'city_id',
        'claimed_steps',
        'completed_at',
        'skipped_at',
    ];

    protected function casts(): array
    {
        return [
            'claimed_steps' => 'array',
            'completed_at' => 'datetime',
            'skipped_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
