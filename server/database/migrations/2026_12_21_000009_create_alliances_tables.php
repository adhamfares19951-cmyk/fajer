<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('alliances', function (Blueprint $table) {
            $table->id();
            $table->foreignId('kingdom_id')->constrained()->cascadeOnDelete();
            $table->string('name', 40);
            $table->string('tag', 6);
            $table->string('emblem', 24)->default('crescent');
            $table->string('join_mode', 16)->default('open'); // open | approval
            $table->foreignId('leader_city_id')->nullable()->constrained('cities')->nullOnDelete();
            $table->string('description', 200)->nullable();
            $table->unsignedBigInteger('power')->default(0);
            $table->timestamps();

            $table->unique(['kingdom_id', 'tag']);
            $table->unique(['kingdom_id', 'name']);
        });

        Schema::create('alliance_members', function (Blueprint $table) {
            $table->id();
            $table->foreignId('alliance_id')->constrained()->cascadeOnDelete();
            $table->foreignId('city_id')->unique()->constrained()->cascadeOnDelete();
            $table->unsignedTinyInteger('rank')->default(1); // R1..R5
            $table->unsignedInteger('honor_points')->default(0);
            $table->unsignedBigInteger('total_donated')->default(0);
            $table->unsignedSmallInteger('donations_today')->default(0);
            $table->string('donations_day', 10)->nullable();
            $table->unsignedSmallInteger('weekly_shard_buys')->default(0);
            $table->string('weekly_shard_week', 10)->nullable();
            $table->timestamp('last_active_at')->useCurrent();
            $table->timestamp('joined_at')->useCurrent();
            $table->timestamps();

            $table->index(['alliance_id', 'rank']);
        });

        Schema::create('alliance_join_requests', function (Blueprint $table) {
            $table->id();
            $table->foreignId('alliance_id')->constrained()->cascadeOnDelete();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('status', 16)->default('pending'); // pending | approved | rejected
            $table->timestamps();

            $table->unique(['alliance_id', 'city_id']);
        });

        Schema::create('alliance_helps', function (Blueprint $table) {
            $table->id();
            $table->foreignId('alliance_id')->constrained()->cascadeOnDelete();
            $table->foreignId('timed_action_id')->constrained()->cascadeOnDelete();
            $table->foreignId('helper_city_id')->constrained('cities')->cascadeOnDelete();
            $table->unsignedInteger('seconds_reduced');
            $table->timestamps();

            $table->unique(['timed_action_id', 'helper_city_id']);
        });

        Schema::create('alliance_techs', function (Blueprint $table) {
            $table->id();
            $table->foreignId('alliance_id')->constrained()->cascadeOnDelete();
            $table->string('tech_key', 40);
            $table->unsignedTinyInteger('level')->default(0);
            $table->unsignedInteger('xp')->default(0);
            $table->timestamps();

            $table->unique(['alliance_id', 'tech_key']);
        });

        Schema::create('alliance_events', function (Blueprint $table) {
            $table->id();
            $table->foreignId('alliance_id')->constrained()->cascadeOnDelete();
            $table->string('type', 32);
            $table->string('actor_name', 60);
            $table->json('data')->nullable();
            $table->timestamps();

            $table->index(['alliance_id', 'id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('alliance_events');
        Schema::dropIfExists('alliance_techs');
        Schema::dropIfExists('alliance_helps');
        Schema::dropIfExists('alliance_join_requests');
        Schema::dropIfExists('alliance_members');
        Schema::dropIfExists('alliances');
    }
};
