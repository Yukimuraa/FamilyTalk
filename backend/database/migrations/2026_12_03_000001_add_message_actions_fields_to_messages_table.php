<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('messages', function (Blueprint $table) {
            $table->foreignId('reply_to_message_id')
                ->nullable()
                ->after('sender_id')
                ->constrained('messages')
                ->nullOnDelete();
            $table->timestamp('pinned_at')->nullable()->after('processed_at');
            $table->foreignId('pinned_by_id')
                ->nullable()
                ->after('pinned_at')
                ->constrained('users')
                ->nullOnDelete();
            $table->timestamp('unsent_at')->nullable()->after('pinned_by_id');

            $table->index(['conversation_id', 'pinned_at']);
        });
    }

    public function down(): void
    {
        Schema::table('messages', function (Blueprint $table) {
            $table->dropIndex(['conversation_id', 'pinned_at']);
            $table->dropConstrainedForeignId('pinned_by_id');
            $table->dropConstrainedForeignId('reply_to_message_id');
            $table->dropColumn(['pinned_at', 'unsent_at']);
        });
    }
};
