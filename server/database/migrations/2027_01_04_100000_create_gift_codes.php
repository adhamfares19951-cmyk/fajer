<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Night 3 / stage 6: gift codes and who claimed them. */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('gift_codes', function (Blueprint $table): void {
            $table->id();
            $table->string('code', 32)->unique();
            $table->json('reward');
            $table->unsignedInteger('max_uses')->default(0); // 0 means no limit
            $table->unsignedInteger('uses')->default(0);
            $table->timestamp('starts_at')->nullable();
            $table->timestamp('ends_at')->nullable();
            $table->boolean('active')->default(true);
            $table->timestamps();
        });

        Schema::create('gift_code_claims', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('gift_code_id')->constrained()->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->timestamp('claimed_at');
            $table->timestamps();
            $table->unique(['gift_code_id', 'user_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('gift_code_claims');
        Schema::dropIfExists('gift_codes');
    }
};
