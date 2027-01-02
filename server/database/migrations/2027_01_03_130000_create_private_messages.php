<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Night 3 / stage 3: one-to-one messages inside a kingdom, plus the "who can message me" setting. */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('private_messages', function (Blueprint $table) {
            $table->id();
            $table->foreignId('kingdom_id')->constrained('kingdoms')->cascadeOnDelete();
            $table->foreignId('sender_city_id')->constrained('cities')->cascadeOnDelete();
            $table->foreignId('recipient_city_id')->constrained('cities')->cascadeOnDelete();
            $table->string('client_message_id', 64);
            $table->text('body');
            $table->timestamp('read_at')->nullable();
            $table->timestamps();

            $table->unique(['sender_city_id', 'client_message_id']);
            $table->index(['recipient_city_id', 'read_at']);
            $table->index(['sender_city_id', 'recipient_city_id', 'id']);
        });

        Schema::table('cities', function (Blueprint $table) {
            // everyone | friends_alliance | nobody. Null means the default from social.php.
            $table->string('message_policy', 24)->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('cities', function (Blueprint $table) {
            $table->dropColumn('message_policy');
        });

        Schema::dropIfExists('private_messages');
    }
};
