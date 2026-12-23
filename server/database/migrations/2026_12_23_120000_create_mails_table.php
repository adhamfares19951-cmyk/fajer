<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('mails', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('category', 20); // battle | scout | system
            $table->string('title', 140)->default('');
            $table->string('title_key', 80)->nullable();
            $table->text('body')->nullable();
            $table->string('body_key', 80)->nullable();
            $table->foreignId('battle_report_id')->nullable()->constrained('battle_reports')->nullOnDelete();
            $table->json('data')->nullable();
            $table->json('attachments')->nullable();
            $table->timestamp('claimed_at')->nullable();
            $table->timestamp('read_at')->nullable();
            $table->timestamp('expires_at');
            $table->timestamps();

            $table->index(['city_id', 'category', 'created_at']);
            $table->index(['city_id', 'read_at', 'expires_at']);
            $table->index('expires_at');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('mails');
    }
};
