<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Alliance extends Model
{
    public const JOIN_OPEN = 'open';

    public const JOIN_APPROVAL = 'approval';

    protected $fillable = [
        'kingdom_id',
        'name',
        'tag',
        'emblem',
        'join_mode',
        'leader_city_id',
        'description',
        'min_palace_level',
        'min_power',
        'power',
    ];

    protected function casts(): array
    {
        return [
            'power' => 'integer',
            'min_palace_level' => 'integer',
            'min_power' => 'integer',
        ];
    }

    /** @return BelongsTo<Kingdom, $this> */
    public function kingdom(): BelongsTo
    {
        return $this->belongsTo(Kingdom::class);
    }

    /** @return BelongsTo<City, $this> */
    public function leader(): BelongsTo
    {
        return $this->belongsTo(City::class, 'leader_city_id');
    }

    /** @return HasMany<AllianceMember, $this> */
    public function members(): HasMany
    {
        return $this->hasMany(AllianceMember::class);
    }

    /** @return HasMany<AllianceJoinRequest, $this> */
    public function joinRequests(): HasMany
    {
        return $this->hasMany(AllianceJoinRequest::class);
    }

    /** @return HasMany<AllianceTech, $this> */
    public function techs(): HasMany
    {
        return $this->hasMany(AllianceTech::class);
    }

    /** @return HasMany<AllianceEvent, $this> */
    public function events(): HasMany
    {
        return $this->hasMany(AllianceEvent::class);
    }
}
