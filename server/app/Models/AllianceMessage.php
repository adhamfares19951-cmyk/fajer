<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class AllianceMessage extends Model
{
    public $timestamps = false;

    protected $fillable = [
        'alliance_id',
        'sender_user_id',
        'sender_city_id',
        'client_message_id',
        'sender_name',
        'sender_rank',
        'type',
        'body',
        'meta',
        'created_at',
    ];

    protected function casts(): array
    {
        return [
            'alliance_id' => 'integer',
            'sender_user_id' => 'integer',
            'sender_city_id' => 'integer',
            'sender_rank' => 'integer',
            'meta' => 'array',
            'created_at' => 'datetime',
        ];
    }

    /** @return BelongsTo<Alliance, $this> */
    public function alliance(): BelongsTo
    {
        return $this->belongsTo(Alliance::class);
    }

    /** @return BelongsTo<User, $this> */
    public function senderUser(): BelongsTo
    {
        return $this->belongsTo(User::class, 'sender_user_id');
    }

    /** @return BelongsTo<City, $this> */
    public function senderCity(): BelongsTo
    {
        return $this->belongsTo(City::class, 'sender_city_id');
    }
}
