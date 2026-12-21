<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\MorphTo;

/** Audit trail of every resource change (CLAUDE.md §3.6). */
class ResourceLedger extends Model
{
    protected $table = 'resource_ledger';

    public const UPDATED_AT = null;

    protected $fillable = ['city_id', 'resource', 'delta', 'reason', 'ref_type', 'ref_id'];

    protected function casts(): array
    {
        return [
            'delta' => 'float',
        ];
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
