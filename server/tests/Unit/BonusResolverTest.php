<?php

namespace Tests\Unit;

use App\Game\Services\BonusResolver;
use Tests\TestCase;

class BonusResolverTest extends TestCase
{
    public function test_each_source_is_clamped_to_its_configured_cap(): void
    {
        $resolver = app(BonusResolver::class);

        $expected = [
            'research' => 0.60,
            'hero' => 0.35,
            'emir_gear' => 0.40,
            'emir_skills' => 0.15,
            'pets' => 0.10,
            'titles' => 0.10,
            'buffs' => 0.20,
            'alliance' => 0.10,
        ];

        foreach ($expected as $source => $cap) {
            $result = $resolver->aggregate([
                $source => ['infantry_attack' => 0.99],
            ]);

            $this->assertEqualsWithDelta(
                $cap,
                $result['infantry_attack'],
                0.0001,
                "Source [{$source}] should be capped at {$cap}",
            );
        }
    }

    public function test_combined_sources_are_clamped_to_global_cap(): void
    {
        $resolver = app(BonusResolver::class);

        // Sum of individual caps is 0.60 + 0.35 + 0.40 + 0.15 + 0.10 + 0.10 + 0.20 = 1.90 -> war stats stop at 1.50.
        $result = $resolver->aggregate([
            'research' => ['infantry_attack' => 0.90],
            'hero' => ['infantry_attack' => 0.50],
            'emir_gear' => ['infantry_attack' => 0.60],
            'emir_skills' => ['infantry_attack' => 0.30],
            'pets' => ['infantry_attack' => 0.20],
            'titles' => ['infantry_attack' => 0.20],
            'buffs' => ['infantry_attack' => 0.40],
        ]);

        $this->assertEqualsWithDelta(1.50, $result['infantry_attack'], 0.0001);
    }

    public function test_only_war_stats_get_the_higher_ceilings(): void
    {
        $sources = ['research', 'hero', 'emir_gear', 'emir_skills', 'pets', 'titles', 'buffs', 'alliance', 'camp'];
        $resolver = app(BonusResolver::class);

        foreach (['construction_speed', 'research_speed', 'training_speed', 'wheat_production', 'wall_defense', 'hospital_capacity'] as $stat) {
            $this->assertEqualsWithDelta(0.30, $resolver->aggregate(['research' => [$stat => 0.9]])[$stat], 0.0001);
            $this->assertEqualsWithDelta(1.00, $resolver->aggregate(array_fill_keys($sources, [$stat => 0.9]))[$stat], 0.0001);
        }
        foreach (['all_attack', 'all_defense', 'siege_defense'] as $stat) {
            $this->assertEqualsWithDelta(0.60, $resolver->aggregate(['research' => [$stat => 0.9]])[$stat], 0.0001);
            $this->assertEqualsWithDelta(1.50, $resolver->aggregate(array_fill_keys($sources, [$stat => 0.9]))[$stat], 0.0001);
        }
    }

    public function test_speed_and_multiplier_helpers(): void
    {
        $resolver = app(BonusResolver::class);

        // 100s with +25% speed => ceil(100 / 1.25) = 80s
        $this->assertSame(80, $resolver->applySpeed(100, 0.25));
        // 100s with 0% speed => 100s
        $this->assertSame(100, $resolver->applySpeed(100, 0.0));
        // 100 base with +20% bonus => 120.0
        $this->assertEqualsWithDelta(120.0, $resolver->applyMultiplier(100.0, 0.20), 0.0001);
    }
}
