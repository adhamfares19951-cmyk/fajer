<?php

/*
| Night 3 / stage 1: how long the noisy tables keep their rows.
|
| The prune command reads these numbers; nothing else does. Favourite mails are never pruned
| (stage 2), and a battle report that a mail, an active march or a rally still points at is
| never deleted whatever its age.
*/

return [

    // Battle reports older than this are pruned, in batches.
    'battle_reports_days' => 90,

    // Notifications, only when the table exists.
    'notifications_days' => 30,

    // Private messages (stage 3).
    'private_messages_days' => 60,

    // Rows deleted per query, so a big table never locks for long.
    'chunk' => 500,

];
