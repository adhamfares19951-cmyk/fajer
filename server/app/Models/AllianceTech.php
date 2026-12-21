<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class AllianceTech extends Model
{
    protected $table = 'alliance_techs';

    protected $fillable = ['alliance_id', 'tech_key', 'level', 'xp'];

    protected function casts(): array
    {
        return [
            'level' => 'integer',
            'xp' => 'integer',
        ];
    }

    /** @return BelongsTo<Alliance, $this> */
    public function alliance(): BelongsTo
    {
        return $this->belongsTo(Alliance::class);
    }
}
