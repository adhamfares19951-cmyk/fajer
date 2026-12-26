<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class ContentReport extends Model
{
    public const TARGET_PLAYER = 'player';

    public const TARGET_ALLIANCE = 'alliance';

    public const TARGET_ALLIANCE_MESSAGE = 'alliance_message';

    public const STATUS_OPEN = 'open';

    public const STATUS_RESOLVED = 'resolved';

    public const STATUS_DISMISSED = 'dismissed';

    protected $table = 'reports';

    protected $fillable = [
        'reporter_user_id',
        'target_type',
        'target_id',
        'target_snapshot',
        'reason',
        'details',
        'status',
        'moderator_action',
        'moderator_note',
        'resolved_at',
    ];

    protected function casts(): array
    {
        return [
            'target_id' => 'integer',
            'target_snapshot' => 'array',
            'resolved_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<User, $this> */
    public function reporter(): BelongsTo
    {
        return $this->belongsTo(User::class, 'reporter_user_id');
    }
}
