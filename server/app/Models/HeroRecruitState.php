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
        'legendary_univ_week',
        'legendary_univ_used',
        'summon_seals',
        'first_pull_done',
        'free_basic_at',
        'free_advanced_at',
    ];

    protected function casts(): array
    {
        return [
            'advanced_pity' => 'integer',
            'universal_shards' => 'integer',
            'legendary_univ_used' => 'integer',
            'summon_seals' => 'integer',
            'first_pull_done' => 'boolean',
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
