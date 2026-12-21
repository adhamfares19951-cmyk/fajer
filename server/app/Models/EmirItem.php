<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class EmirItem extends Model
{
    protected $fillable = [
        'city_id',
        'set_key',
        'slot_type',
        'quality',
        'equipped_slot',
        'crafting_locked',
    ];

    protected function casts(): array
    {
        return [
            'crafting_locked' => 'boolean',
        ];
    }

    /** @return BelongsTo<City, $this> */
    public function city(): BelongsTo
    {
        return $this->belongsTo(City::class);
    }

    /** @return HasMany<EmirItemGem, $this> */
    public function gems(): HasMany
    {
        return $this->hasMany(EmirItemGem::class, 'emir_item_id');
    }
}
