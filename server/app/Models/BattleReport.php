<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class BattleReport extends Model
{
    protected $fillable = [
        'attacker_city_id',
        'defender_city_id',
        'mode',
        'target_label',
        'seed',
        'winner',
        'input',
        'result',
        'round_log',
        'read_at',
    ];

    protected function casts(): array
    {
        return [
            'seed' => 'integer',
            'input' => 'array',
            'result' => 'array',
            'round_log' => 'array',
            'read_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function attackerCity(): BelongsTo
    {
        return $this->belongsTo(City::class, 'attacker_city_id');
    }

    /** @return BelongsTo<City, $this> */
    public function defenderCity(): BelongsTo
    {
        return $this->belongsTo(City::class, 'defender_city_id');
    }
}
