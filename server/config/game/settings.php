<?php

/*
| Player settings: which push notifications can be switched off, and the block list.
*/

return [

    // Every notification type NotificationService sends must be one of these.
    'notification_types' => ['timers', 'attacks', 'gifts', 'alliance'],

    // Longest block list one account can keep.
    'max_blocks' => 100,

];
