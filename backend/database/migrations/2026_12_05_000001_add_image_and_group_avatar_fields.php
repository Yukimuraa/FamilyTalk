<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('messages', function (Blueprint $table) {
            $table->string('image_path', 255)->nullable()->after('audio_size_bytes');
            $table->string('image_mime_type', 100)->nullable()->after('image_path');
            $table->unsignedInteger('image_size_bytes')->nullable()->after('image_mime_type');
        });

        Schema::table('family_groups', function (Blueprint $table) {
            $table->string('avatar_path', 255)->nullable()->after('invitation_code');
        });
    }

    public function down(): void
    {
        Schema::table('messages', function (Blueprint $table) {
            $table->dropColumn([
                'image_path',
                'image_mime_type',
                'image_size_bytes',
            ]);
        });

        Schema::table('family_groups', function (Blueprint $table) {
            $table->dropColumn('avatar_path');
        });
    }
};
