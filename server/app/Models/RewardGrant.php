<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\MorphTo;

/** Idempotency record of every unified reward grant (Batch 24a). */
class RewardGrant extends Model
{
    protected $table = 'reward_grants';

    public const UPDATED_AT = null;

    protected $fillable = [
        'user_id',
        'city_id',
        'idempotency_key',
        'reason',
        'bundle',
        'granted',
        'ref_type',
        'ref_id',
    ];

    protected function casts(): array
    {
        return [
            'bundle' => 'array',
            'granted' => 'array',
        ];
    }

    /** @return BelongsTo<User, $this> */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }

    public function ref(): MorphTo
    {
        return $this->morphTo();
    }
}
