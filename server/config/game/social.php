<?php

/*
| Night 3: mail favourites and sharing (stage 2), friends and private messages (stage 3).
| Every number here is the one written in the task; nothing existing was changed.
*/

return [

    // Stage 2 — mail
    'mail_star_limit' => 50,        // favourite mails per city
    'mail_share_per_hour' => 5,     // battle reports shared with the alliance per hour

    // Stage 3 — friends and private messages
    'max_friends' => 50,
    'max_pending_requests' => 20,
    'message_max_length' => 300,
    'messages_per_minute' => 10,
    'min_palace_for_stranger_message' => 5,
    'default_message_policy' => 'friends_alliance', // everyone | friends_alliance | nobody

];
