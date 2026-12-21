<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class UserWallet extends Model
{
    protected $fillable = ['user_id', 'gold', 'vip_points', 'vip_level'];

    protected function casts(): array
    {
        return [
            'gold' => 'integer',
            'vip_points' => 'integer',
            'vip_level' => 'integer',
        ];
    }

    /** @return BelongsTo<User, $this> */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
