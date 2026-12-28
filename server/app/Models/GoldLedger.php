<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\MorphTo;

/** Immutable append-only audit trail of every gold balance change (Batch 24a). */
class GoldLedger extends Model
{
    protected $table = 'gold_ledger';

    public const UPDATED_AT = null;

    protected $fillable = [
        'user_id',
        'delta',
        'balance_after',
        'reason',
        'idempotency_key',
        'ref_type',
        'ref_id',
    ];

    protected function casts(): array
    {
        return [
            'delta' => 'integer',
            'balance_after' => 'integer',
        ];
    }

    /** @return BelongsTo<User, $this> */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function ref(): MorphTo
    {
        return $this->morphTo();
    }
}
