<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class UserVip extends Model
{
    protected $fillable = [
        'user_id',
        'points',
        'level',
        'last_daily_claim_day',
        'subscription_until',
        'cosmetics',
        'equipped_frame',
        'equipped_castle_skin',
    ];

    protected function casts(): array
    {
        return [
            'points' => 'integer',
            'level' => 'integer',
            'subscription_until' => 'datetime',
            'cosmetics' => 'array',
        ];
    }

    /** @return BelongsTo<User, $this> */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function hasActiveSubscription(): bool
    {
        return $this->subscription_until !== null && $this->subscription_until->isFuture();
    }
}
