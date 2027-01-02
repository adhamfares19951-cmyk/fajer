<?php

/*
| Power and bonus caps per stat (CLAUDE.md §17).
| Values are fractions: 0.30 = +30%, 1.00 = +100%.
*/

return [

    'sources' => [
        'research' => 0.30,
        'hero' => 0.35,
        'emir_gear' => 0.40,
        'emir_skills' => 0.15,
        'pets' => 0.10,
        'titles' => 0.10,
        'buffs' => 0.20,
        'alliance' => 0.10,
        'camp' => 0.25,
    ],

    'global' => 1.00,

    // War stats (attack and defense of all troops or one type) have their own ceilings (owner,
    // 2027-01-02). Everything else, such as building or training speed, keeps the numbers above.
    // Each stat is limited alone: all_attack and infantry_attack are two stats.
    'combat' => [
        'sources' => ['research' => 0.60],
        'global' => 1.50,
    ],

];
