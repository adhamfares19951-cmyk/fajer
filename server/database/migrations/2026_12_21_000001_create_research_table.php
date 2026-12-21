<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('research', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('tech_key', 48);
            $table->unsignedTinyInteger('level')->default(0);
            $table->timestamps();

            $table->unique(['city_id', 'tech_key']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('research');
    }
};
