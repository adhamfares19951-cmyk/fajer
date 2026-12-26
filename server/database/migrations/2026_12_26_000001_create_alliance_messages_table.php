<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/*
| Alliance chat messages (Batch 15a).
|
| Account deletion policy (compatible with AccountDeletionService):
| - sender_user_id and sender_city_id both use cascadeOnDelete(), so when a player
|   deletes their account (DELETE /api/v1/account -> AccountDeletionService::deleteUser),
|   all of their chat messages are permanently removed and no PII remains in alliance_messages.
| - Any message previously reported via POST /api/v1/reports keeps an immutable copy of its
|   body, sender metadata, and sent_at inside reports.target_snapshot (JSON, no FK to this table).
| - alliance_id uses cascadeOnDelete(), so dissolved alliances clean up their chat history.
*/
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('alliance_messages', function (Blueprint $table) {
            $table->id();
            $table->foreignId('alliance_id')->constrained()->cascadeOnDelete();
            $table->foreignId('sender_user_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('sender_city_id')->constrained('cities')->cascadeOnDelete();
            $table->string('client_message_id', 64);
            $table->string('sender_name', 60);
            $table->unsignedTinyInteger('sender_rank')->default(1);
            $table->string('body', 300);
            $table->timestamp('created_at')->useCurrent();

            $table->unique(['sender_user_id', 'client_message_id']);
            $table->index(['alliance_id', 'id']);
            $table->index('created_at');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('alliance_messages');
    }
};
