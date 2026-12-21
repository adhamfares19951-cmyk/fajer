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
            'research' => 0.30,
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

        // Sum of individual caps is 0.30 + 0.35 + 0.40 + 0.15 + 0.10 + 0.10 + 0.20 = 1.60 -> global cap 1.00.
        $result = $resolver->aggregate([
            'research' => ['infantry_attack' => 0.50],
            'hero' => ['infantry_attack' => 0.50],
            'emir_gear' => ['infantry_attack' => 0.60],
            'emir_skills' => ['infantry_attack' => 0.30],
            'pets' => ['infantry_attack' => 0.20],
            'titles' => ['infantry_attack' => 0.20],
            'buffs' => ['infantry_attack' => 0.40],
        ]);

        $this->assertEqualsWithDelta(1.00, $result['infantry_attack'], 0.0001);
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
