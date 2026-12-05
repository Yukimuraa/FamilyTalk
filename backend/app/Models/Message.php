<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable([
    'conversation_id',
    'sender_id',
    'reply_to_message_id',
    'type',
    'body',
    'transcript',
    'audio_path',
    'audio_mime_type',
    'audio_duration_ms',
    'audio_size_bytes',
    'image_path',
    'image_mime_type',
    'image_size_bytes',
    'source_language',
    'detected_language',
    'processing_status',
    'processing_error',
    'processed_at',
    'pinned_at',
    'pinned_by_id',
    'unsent_at',
])]
class Message extends Model
{
    public function conversation(): BelongsTo
    {
        return $this->belongsTo(Conversation::class);
    }

    public function sender(): BelongsTo
    {
        return $this->belongsTo(User::class, 'sender_id');
    }

    public function replyTo(): BelongsTo
    {
        return $this->belongsTo(self::class, 'reply_to_message_id');
    }

    public function pinnedBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'pinned_by_id');
    }

    public function translations(): HasMany
    {
        return $this->hasMany(MessageTranslation::class);
    }

    public function deletions(): HasMany
    {
        return $this->hasMany(MessageDeletion::class);
    }

    public function reports(): HasMany
    {
        return $this->hasMany(MessageReport::class);
    }

    public function reminders(): HasMany
    {
        return $this->hasMany(MessageReminder::class);
    }

    public function reactions(): HasMany
    {
        return $this->hasMany(MessageReaction::class);
    }

    public function isUnsent(): bool
    {
        return $this->unsent_at !== null;
    }

    public function isPinned(): bool
    {
        return $this->pinned_at !== null;
    }

    public function isDeletedForUser(int $userId): bool
    {
        return $this->deletions()->where('user_id', $userId)->exists();
    }

    protected function casts(): array
    {
        return [
            'audio_duration_ms' => 'integer',
            'audio_size_bytes' => 'integer',
            'image_size_bytes' => 'integer',
            'processed_at' => 'datetime',
            'pinned_at' => 'datetime',
            'unsent_at' => 'datetime',
        ];
    }
}
