<?php

/*
| Gift codes (night 3, stage 6). A code hands out one reward bundle through RewardService;
| gold is capped and the strongest things in the game are never inside a code.
*/

return [
    // A single code may never give more gold than this.
    'max_gold_per_code' => 500,

    // Reward keys that no code may carry: hero shards of any kind, summon seals and training books.
    'forbidden_reward_keys' => [
        'universal_shards',
        'summon_seals',
        'hero_shard_legendary',
        'shard_legendary',
        'legendary_shard',
        'legendary_shards',
    ],
    'forbidden_item_prefixes' => [
        'hero_book_',
    ],
    // Any key with one of these words in it is refused too, whatever it is called.
    'forbidden_key_words' => [
        'shard',
        'seal',
    ],

    // A generated code is 10 characters, without letters and digits that look alike.
    'code_length' => 10,
    'code_alphabet' => 'ABCDEFGHJKMNPQRSTUVWXYZ23456789',

    // Redemption limits per user.
    'attempts_per_minute' => 5,
    'attempts_per_day' => 20,
];
