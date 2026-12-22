<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class AntiCheatAuditLog extends Model
{
    public const SEVERITY_INFO = 'info';

    public const SEVERITY_FLAG = 'flag';

    protected $fillable = [
        'user_id',
        'target_user_id',
        'device_id',
        'ip_address',
        'event_type',
        'severity',
        'details',
        'reviewed_at',
    ];

    protected function casts(): array
    {
        return [
            'details' => 'array',
            'reviewed_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<User, $this> */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
