<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** Night 3 / stage 1: a city's permanent battle counter, independent of report retention. */
class CityBattleRecord extends Model
{
    protected $table = 'city_battle_records';

    protected $fillable = [
        'city_id',
        'attack_wins', 'attack_losses',
        'defense_wins', 'defense_losses',
        'pve_wins', 'pve_losses',
    ];
}
