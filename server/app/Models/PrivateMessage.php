<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** Night 3 / stage 3: a one-to-one message between two cities of the same kingdom. */
class PrivateMessage extends Model
{
    protected $table = 'private_messages';

    protected $fillable = [
        'kingdom_id',
        'sender_city_id',
        'recipient_city_id',
        'client_message_id',
        'body',
        'read_at',
    ];

    protected $casts = [
        'read_at' => 'datetime',
    ];
}
