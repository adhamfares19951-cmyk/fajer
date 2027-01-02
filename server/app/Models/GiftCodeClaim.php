<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** One player's claim of one code (night 3, stage 6). Unique per code and user. */
class GiftCodeClaim extends Model
{
    protected $fillable = ['gift_code_id', 'user_id', 'claimed_at'];

    protected function casts(): array
    {
        return ['claimed_at' => 'datetime'];
    }
}
