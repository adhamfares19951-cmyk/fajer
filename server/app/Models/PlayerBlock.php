<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class PlayerBlock extends Model
{
    protected $fillable = ['user_id', 'blocked_user_id'];

    /** @return BelongsTo<User, $this> */
    public function blockedUser(): BelongsTo
    {
        return $this->belongsTo(User::class, 'blocked_user_id');
    }
}
