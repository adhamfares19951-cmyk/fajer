<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/*
| Core game tables for milestone 1 (CLAUDE.md §18).
*/
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('kingdoms', function (Blueprint $table) {
            $table->id();
            $table->string('name');
            $table->string('slug')->unique();
            $table->unsignedSmallInteger('map_size')->default(500);
            $table->string('timezone')->default('Asia/Riyadh');
            $table->boolean('open_for_signup')->default(true);
            $table->unsignedInteger('player_count')->default(0);
            $table->timestamp('opened_at')->nullable();
            $table->timestamps();
        });

        // Gold and other account-wide values (CLAUDE.md §16).
        Schema::create('user_wallets', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->unique()->constrained()->cascadeOnDelete();
            $table->unsignedBigInteger('gold')->default(0);
            $table->unsignedInteger('vip_points')->default(0);
            $table->unsignedTinyInteger('vip_level')->default(0);
            $table->timestamps();
        });

        Schema::create('cities', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('kingdom_id')->constrained();
            $table->string('name', 40);
            $table->unsignedSmallInteger('x');
            $table->unsignedSmallInteger('y');
            $table->unsignedTinyInteger('palace_level')->default(1);
            $table->unsignedBigInteger('power')->default(0);
            $table->timestamp('shield_until')->nullable();
            $table->boolean('hungry')->default(false);
            $table->timestamps();

            $table->unique(['user_id', 'kingdom_id']);
            $table->unique(['kingdom_id', 'x', 'y']);
        });

        // Lazy resources: current = min(capacity, amount + rate × hours since updated_at) (CLAUDE.md §3.2).
        Schema::create('city_resources', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('resource', 16);
            $table->decimal('amount', 20, 4)->default(0);
            $table->decimal('rate_per_hour', 14, 4)->default(0);
            $table->unsignedBigInteger('capacity')->default(0);
            $table->timestamp('settled_at');
            $table->timestamps();

            $table->unique(['city_id', 'resource']);
        });

        Schema::create('resource_ledger', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('resource', 16);
            $table->decimal('delta', 20, 4);
            $table->string('reason', 40);
            $table->nullableMorphs('ref');
            $table->timestamp('created_at')->useCurrent();

            $table->index(['city_id', 'created_at']);
        });

        Schema::create('buildings', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('type', 32);
            // Resource plot number; 0 for buildings inside the wall (keeps the unique index working on every database).
            $table->unsignedTinyInteger('plot')->default(0);
            $table->unsignedTinyInteger('level')->default(1);
            $table->timestamps();

            $table->unique(['city_id', 'type', 'plot']);
        });

        // One table for every timer in the game (CLAUDE.md §3.3).
        Schema::create('timed_actions', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('type', 32);
            $table->json('payload')->nullable();
            $table->json('bonus_snapshot')->nullable();
            $table->timestamp('started_at');
            $table->timestamp('finishes_at');
            $table->string('status', 16)->default('pending');
            $table->unsignedInteger('lock_version')->default(0);
            $table->timestamps();

            $table->index(['status', 'finishes_at']);
            $table->index(['city_id', 'type', 'status']);
        });

        // Sparse world map: only occupied tiles are rows (CLAUDE.md §11).
        Schema::create('map_tiles', function (Blueprint $table) {
            $table->id();
            $table->foreignId('kingdom_id')->constrained()->cascadeOnDelete();
            $table->unsignedSmallInteger('x');
            $table->unsignedSmallInteger('y');
            $table->string('type', 24);
            $table->unsignedTinyInteger('level')->default(1);
            $table->foreignId('owner_city_id')->nullable()->constrained('cities')->nullOnDelete();
            $table->unsignedBigInteger('remaining')->nullable();
            $table->json('data')->nullable();
            $table->timestamps();

            $table->unique(['kingdom_id', 'x', 'y']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('map_tiles');
        Schema::dropIfExists('timed_actions');
        Schema::dropIfExists('buildings');
        Schema::dropIfExists('resource_ledger');
        Schema::dropIfExists('city_resources');
        Schema::dropIfExists('cities');
        Schema::dropIfExists('user_wallets');
        Schema::dropIfExists('kingdoms');
    }
};
