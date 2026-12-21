<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class AllianceHelp extends Model
{
    protected $fillable = ['alliance_id', 'timed_action_id', 'helper_city_id', 'seconds_reduced'];

    protected function casts(): array
    {
        return ['seconds_reduced' => 'integer'];
    }

    /** @return BelongsTo<Alliance, $this> */
    public function alliance(): BelongsTo
    {
        return $this->belongsTo(Alliance::class);
    }

    /** @return BelongsTo<TimedAction, $this> */
    public function action(): BelongsTo
    {
        return $this->belongsTo(TimedAction::class, 'timed_action_id');
    }

    /** @return BelongsTo<City, $this> */
    public function helper(): BelongsTo
    {
        return $this->belongsTo(City::class, 'helper_city_id');
    }
}
