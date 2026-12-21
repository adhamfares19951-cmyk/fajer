<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class EmirItemGem extends Model
{
    protected $fillable = ['emir_item_id', 'socket', 'gem_key', 'grade'];

    protected function casts(): array
    {
        return [
            'socket' => 'integer',
            'grade' => 'integer',
        ];
    }

    /** @return BelongsTo<EmirItem, $this> */
    public function item(): BelongsTo
    {
        return $this->belongsTo(EmirItem::class, 'emir_item_id');
    }
}
