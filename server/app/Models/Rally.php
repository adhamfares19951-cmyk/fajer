<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Rally extends Model
{
    public const STATUS_GATHERING = 'gathering';

    public const STATUS_MARCHING = 'marching';

    public const STATUS_RESOLVED = 'resolved';

    public const STATUS_CANCELLED = 'cancelled';

    public const TARGET_CITY = 'city';

    public const TARGET_BIG_RAIDER_CAMP = 'big_raider_camp';

    public const ACTIVE_STATUSES = [
        self::STATUS_GATHERING,
        self::STATUS_MARCHING,
    ];

    protected $fillable = [
        'kingdom_id',
        'alliance_id',
        'leader_city_id',
        'target_type',
        'target_tile_id',
        'target_city_id',
        'target_x',
        'target_y',
        'target_label',
        'target_level',
        'formation',
        'hero_id',
        'hero_key',
        'leader_name',
        'leader_x',
        'leader_y',
        'duration_minutes',
        'max_troops',
        'status',
        'launches_at',
        'launched_at',
        'arrives_at',
        'resolved_at',
        'cancel_reason',
        'battle_report_id',
        'leader_bonuses_snapshot',
        'leader_hungry_snapshot',
    ];

    protected function casts(): array
    {
        return [
            'target_x' => 'integer',
            'target_y' => 'integer',
            'target_level' => 'integer',
            'leader_x' => 'integer',
            'leader_y' => 'integer',
            'duration_minutes' => 'integer',
            'max_troops' => 'integer',
            'launches_at' => 'datetime',
            'launched_at' => 'datetime',
            'arrives_at' => 'datetime',
            'resolved_at' => 'datetime',
            'leader_bonuses_snapshot' => 'array',
            'leader_hungry_snapshot' => 'boolean',
        ];
    }

    /** @return BelongsTo<Alliance, $this> */
    public function alliance(): BelongsTo
    {
        return $this->belongsTo(Alliance::class);
    }

    /** @return BelongsTo<City, $this> */
    public function leaderCity(): BelongsTo
    {
        return $this->belongsTo(City::class, 'leader_city_id');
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

    /** @return HasMany<RallyParticipant, $this> */
    public function participants(): HasMany
    {
        return $this->hasMany(RallyParticipant::class);
    }

    /** @return BelongsTo<BattleReport, $this> */
    public function battleReport(): BelongsTo
    {
        return $this->belongsTo(BattleReport::class, 'battle_report_id');
    }
}
