<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('troops', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('type', 24);
            $table->unsignedTinyInteger('tier');
            $table->unsignedInteger('count')->default(0);
            $table->unsignedInteger('wounded')->default(0);
            $table->timestamps();

            $table->unique(['city_id', 'type', 'tier']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('troops');
    }
};
