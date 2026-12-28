<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Purchase extends Model
{
    public const STATUS_VERIFIED = 'verified';

    public const STATUS_REJECTED = 'rejected';

    public const STATUS_REFUNDED = 'refunded';

    protected $fillable = [
        'user_id',
        'platform',
        'product_id',
        'amount_cents',
        'currency',
        'purchase_token',
        'purchase_token_hash',
        'order_id',
        'status',
        'gold_granted',
        'vip_points_granted',
        'payload',
        'verified_at',
    ];

    protected function casts(): array
    {
        return [
            'amount_cents' => 'integer',
            'gold_granted' => 'integer',
            'vip_points_granted' => 'integer',
            'payload' => 'array',
            'verified_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<User, $this> */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
