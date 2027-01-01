<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class March extends Model
{
    public const STATUS_MARCHING = 'marching';

    public const STATUS_GARRISONED = 'garrisoned';

    public const STATUS_RALLY_WAITING = 'rally_waiting';

    public const STATUS_RETURNING = 'returning';

    public const STATUS_DONE = 'done';

    public const PURPOSE_REINFORCE = 'reinforce';

    public const PURPOSE_RALLY = 'rally';

    /** All statuses that occupy one of the sender's active march slots. */
    public const ACTIVE_STATUSES = [
        self::STATUS_MARCHING,
        self::STATUS_GARRISONED,
        self::STATUS_RALLY_WAITING,
        self::STATUS_RETURNING,
    ];

    protected $fillable = [
        'city_id',
        'hero_id',
        'target_tile_id',
        'target_city_id',
        'rally_id',
        'purpose',
        'formation',
        'from_x',
        'from_y',
        'to_x',
        'to_y',
        'troops',
        'loot',
        'departs_at',
        'arrives_at',
        'returns_at',
        'status',
        'battle_report_id',
        'request_id',
    ];

    protected function casts(): array
    {
        return [
            'from_x' => 'integer',
            'from_y' => 'integer',
            'to_x' => 'integer',
            'to_y' => 'integer',
            'troops' => 'array',
            'loot' => 'array',
            'departs_at' => 'datetime',
            'arrives_at' => 'datetime',
            'returns_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }

    /** @return BelongsTo<City, $this> */
    public function targetCity(): BelongsTo
    {
        return $this->belongsTo(City::class, 'target_city_id');
    }

    /** @return BelongsTo<MapTile, $this> */
    public function targetTile(): BelongsTo
    {
        return $this->belongsTo(MapTile::class, 'target_tile_id');
    }
}
