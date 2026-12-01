<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('conversations', function (Blueprint $table) {
            $table->id();
            $table->foreignId('family_group_id')->constrained('family_groups')->cascadeOnDelete();
            $table->string('name', 120);
            $table->timestamp('last_message_at')->nullable()->index();
            $table->timestamps();

            $table->unique('family_group_id');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('conversations');
    }
};
