<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

class City extends Model
{
    protected $fillable = ['user_id', 'kingdom_id', 'name', 'x', 'y', 'palace_level', 'power', 'shield_until', 'newbie_shield', 'shield_bought_at', 'alliance_cooldown_until', 'equipped_title', 'hungry'];

    protected function casts(): array
    {
        return [
            'x' => 'integer',
            'y' => 'integer',
            'palace_level' => 'integer',
            'power' => 'integer',
            'shield_until' => 'datetime',
            'newbie_shield' => 'boolean',
            'shield_bought_at' => 'datetime',
            'alliance_cooldown_until' => 'datetime',
            'hungry' => 'boolean',
        ];
    }

    /** @return BelongsTo<User, $this> */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    /** @return BelongsTo<Kingdom, $this> */
    public function kingdom(): BelongsTo
    {
        return $this->belongsTo(Kingdom::class);
    }

    /** @return HasMany<Building, $this> */
    public function buildings(): HasMany
    {
        return $this->hasMany(Building::class);
    }

    /** @return HasMany<CityResource, $this> */
    public function resources(): HasMany
    {
        return $this->hasMany(CityResource::class);
    }

    /** @return HasMany<InventoryItem, $this> */
    public function inventory(): HasMany
    {
        return $this->hasMany(InventoryItem::class);
    }

    /** @return HasMany<TimedAction, $this> */
    public function timedActions(): HasMany
    {
        return $this->hasMany(TimedAction::class);
    }

    /** @return HasMany<Troop, $this> */
    public function troops(): HasMany
    {
        return $this->hasMany(Troop::class);
    }

    /** @return HasMany<Research, $this> */
    public function research(): HasMany
    {
        return $this->hasMany(Research::class);
    }

    /** @return HasMany<PlayerHero, $this> */
    public function heroes(): HasMany
    {
        return $this->hasMany(PlayerHero::class);
    }

    /** @return HasOne<HeroRecruitState, $this> */
    public function heroRecruitState(): HasOne
    {
        return $this->hasOne(HeroRecruitState::class);
    }

    /** @return HasOne<Emir, $this> */
    public function emir(): HasOne
    {
        return $this->hasOne(Emir::class);
    }

    /** @return HasMany<EmirItem, $this> */
    public function emirItems(): HasMany
    {
        return $this->hasMany(EmirItem::class);
    }

    /** @return HasMany<Material, $this> */
    public function materials(): HasMany
    {
        return $this->hasMany(Material::class);
    }

    /** @return HasMany<Gem, $this> */
    public function gems(): HasMany
    {
        return $this->hasMany(Gem::class);
    }

    /** @return HasMany<EmirLoadout, $this> */
    public function emirLoadouts(): HasMany
    {
        return $this->hasMany(EmirLoadout::class);
    }

    /** @return HasMany<EmirSkill, $this> */
    public function emirSkills(): HasMany
    {
        return $this->hasMany(EmirSkill::class);
    }

    /** @return HasMany<EmirSkillCooldown, $this> */
    public function emirSkillCooldowns(): HasMany
    {
        return $this->hasMany(EmirSkillCooldown::class);
    }

    /** @return HasMany<March, $this> */
    public function marches(): HasMany
    {
        return $this->hasMany(March::class);
    }

    /** @return HasOne<AllianceMember, $this> */
    public function allianceMember(): HasOne
    {
        return $this->hasOne(AllianceMember::class);
    }

    /**
     * The alliance this city belongs to, or null.
     *
     * The membership lives in `alliance_members`, never on the city row, so reading `$city->alliance_id`
     * used to answer null for everyone: the alliance share always said "join an alliance first" and a
     * player card never showed a tag. Eager-load `allianceMember` when you list cities.
     */
    public function getAllianceIdAttribute(): ?int
    {
        $this->loadMissing('allianceMember');

        return $this->allianceMember === null ? null : (int) $this->allianceMember->alliance_id;
    }

    /** This city's rank inside its alliance, 0 when it has none. */
    public function getAllianceRankAttribute(): int
    {
        $this->loadMissing('allianceMember');

        return $this->allianceMember === null ? 0 : (int) $this->allianceMember->rank;
    }

    /** @return HasOne<CityPetState, $this> */
    public function petState(): HasOne
    {
        return $this->hasOne(CityPetState::class);
    }

    /** @return HasMany<PlayerPet, $this> */
    public function pets(): HasMany
    {
        return $this->hasMany(PlayerPet::class);
    }

    /** @return HasMany<HuntRun, $this> */
    public function huntRuns(): HasMany
    {
        return $this->hasMany(HuntRun::class);
    }

    /** @return HasOne<TutorialState, $this> */
    public function tutorialState(): HasOne
    {
        return $this->hasOne(TutorialState::class);
    }

    public function hasShield(): bool
    {
        return $this->shield_until !== null && $this->shield_until->isFuture();
    }
}
