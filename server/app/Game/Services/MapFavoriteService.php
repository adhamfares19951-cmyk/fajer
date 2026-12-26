<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\MapFavorite;
use Illuminate\Database\Eloquent\ModelNotFoundException;

/**
 * Saved world map favorite coordinates (المفضلة) — Batch 17.
 */
class MapFavoriteService
{
    public function maxFavorites(): int
    {
        return max(1, (int) (GameConfig::map()['favorites_max'] ?? 10));
    }

    /**
     * @return list<array{id: int, x: int, y: int, label: ?string}>
     */
    public function list(City $city): array
    {
        return MapFavorite::query()
            ->where('city_id', $city->id)
            ->orderBy('id')
            ->get()
            ->map(fn (MapFavorite $f) => [
                'id' => (int) $f->id,
                'x' => (int) $f->x,
                'y' => (int) $f->y,
                'label' => $f->label,
            ])
            ->values()
            ->all();
    }

    /**
     * Save or update a favorite coordinate inside map bounds.
     *
     * @return array{id: int, x: int, y: int, label: ?string}
     */
    public function addOrUpdate(City $city, int $x, int $y, ?string $label = null): array
    {
        $mapSize = (int) ($city->kingdom?->map_size ?? GameConfig::map()['size'] ?? 500);
        if ($x < 0 || $y < 0 || $x >= $mapSize || $y >= $mapSize) {
            throw new GameRuleViolation('out_of_bounds', 'Coordinates are outside the map.');
        }

        $cleanLabel = $label !== null ? trim($label) : null;
        if ($cleanLabel === '') {
            $cleanLabel = null;
        }

        $existing = MapFavorite::query()
            ->where('city_id', $city->id)
            ->where('x', $x)
            ->where('y', $y)
            ->first();

        if ($existing !== null) {
            $existing->label = $cleanLabel;
            $existing->save();
            $fav = $existing;
        } else {
            $count = MapFavorite::query()->where('city_id', $city->id)->count();
            if ($count >= $this->maxFavorites()) {
                throw new GameRuleViolation('favorites_full', 'Favorites list is full.');
            }
            $fav = MapFavorite::create([
                'city_id' => $city->id,
                'x' => $x,
                'y' => $y,
                'label' => $cleanLabel,
            ]);
        }

        return [
            'id' => (int) $fav->id,
            'x' => (int) $fav->x,
            'y' => (int) $fav->y,
            'label' => $fav->label,
        ];
    }

    /** Delete a favorite owned by $city; another city's favorite returns 404. */
    public function delete(City $city, int $favoriteId): void
    {
        $fav = MapFavorite::query()->find($favoriteId);
        if ($fav === null || (int) $fav->city_id !== (int) $city->id) {
            throw (new ModelNotFoundException)->setModel(MapFavorite::class, [$favoriteId]);
        }

        $fav->delete();
    }
}
