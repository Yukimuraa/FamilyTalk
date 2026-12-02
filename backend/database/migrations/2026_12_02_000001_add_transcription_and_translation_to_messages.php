<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('messages', function (Blueprint $table) {
            $table->text('transcript')->nullable()->after('body');
            $table->string('detected_language', 16)->nullable()->after('source_language');
            $table->string('processing_status', 20)->nullable()->index()->after('detected_language');
            $table->string('processing_error', 255)->nullable()->after('processing_status');
            $table->timestamp('processed_at')->nullable()->after('processing_error');
        });

        Schema::create('message_translations', function (Blueprint $table) {
            $table->id();
            $table->foreignId('message_id')->constrained('messages')->cascadeOnDelete();
            $table->string('target_language', 16);
            $table->text('translated_text');
            $table->string('provider', 50)->nullable();
            $table->timestamps();

            $table->unique(['message_id', 'target_language']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('message_translations');

        Schema::table('messages', function (Blueprint $table) {
            $table->dropIndex(['processing_status']);
            $table->dropColumn([
                'transcript',
                'detected_language',
                'processing_status',
                'processing_error',
                'processed_at',
            ]);
        });
    }
};
