<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('family_group_members', function (Blueprint $table) {
            $table->unsignedBigInteger('last_read_message_id')->nullable()->after('joined_at')->index();
            $table->timestamp('last_read_at')->nullable()->after('last_read_message_id');
        });

        Schema::table('messages', function (Blueprint $table) {
            $table->index(['conversation_id', 'updated_at']);
        });
    }

    public function down(): void
    {
        Schema::table('messages', function (Blueprint $table) {
            $table->dropIndex(['conversation_id', 'updated_at']);
        });

        Schema::table('family_group_members', function (Blueprint $table) {
            $table->dropIndex(['last_read_message_id']);
            $table->dropColumn([
                'last_read_message_id',
                'last_read_at',
            ]);
        });
    }
};
