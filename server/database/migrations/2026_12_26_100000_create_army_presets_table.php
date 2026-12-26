<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('army_presets', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->unsignedTinyInteger('slot');
            $table->string('name', 40)->nullable();
            $table->json('troops');
            $table->timestamps();

            $table->unique(['city_id', 'slot']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('army_presets');
    }
};
