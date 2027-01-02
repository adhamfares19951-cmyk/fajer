<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** Night 3 / stage 3: one row per pair of cities, in either direction of the request. */
class Friendship extends Model
{
    public const PENDING = 'pending';

    public const ACCEPTED = 'accepted';

    protected $table = 'friendships';

    protected $fillable = [
        'city_id',
        'friend_city_id',
        'requested_by_city_id',
        'status',
        'accepted_at',
    ];

    protected $casts = [
        'accepted_at' => 'datetime',
    ];
}
