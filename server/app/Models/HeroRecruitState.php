<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class HeroRecruitState extends Model
{
    protected $fillable = [
        'city_id',
        'advanced_pity',
        'universal_shards',
        'summon_seals',
        'free_basic_at',
        'free_advanced_at',
    ];

    protected function casts(): array
    {
        return [
            'advanced_pity' => 'integer',
            'universal_shards' => 'integer',
            'summon_seals' => 'integer',
            'free_basic_at' => 'datetime',
            'free_advanced_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }
}
