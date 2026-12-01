<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('messages', function (Blueprint $table) {
            $table->string('type', 20)->default('text')->after('sender_id')->index();
            $table->text('body')->nullable()->change();
            $table->string('audio_path', 255)->nullable()->after('body');
            $table->string('audio_mime_type', 100)->nullable()->after('audio_path');
            $table->unsignedInteger('audio_duration_ms')->nullable()->after('audio_mime_type');
            $table->unsignedInteger('audio_size_bytes')->nullable()->after('audio_duration_ms');
            $table->string('source_language', 10)->nullable()->after('audio_size_bytes');
        });
    }

    public function down(): void
    {
        Schema::table('messages', function (Blueprint $table) {
            $table->dropIndex(['type']);
            $table->dropColumn([
                'type',
                'audio_path',
                'audio_mime_type',
                'audio_duration_ms',
                'audio_size_bytes',
                'source_language',
            ]);
            $table->text('body')->nullable(false)->change();
        });
    }
};
