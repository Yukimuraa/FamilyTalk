<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable([
    'conversation_id',
    'sender_id',
    'type',
    'body',
    'transcript',
    'audio_path',
    'audio_mime_type',
    'audio_duration_ms',
    'audio_size_bytes',
    'source_language',
    'detected_language',
    'processing_status',
    'processing_error',
    'processed_at',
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

    public function translations(): HasMany
    {
        return $this->hasMany(MessageTranslation::class);
    }

    protected function casts(): array
    {
        return [
            'audio_duration_ms' => 'integer',
            'audio_size_bytes' => 'integer',
            'processed_at' => 'datetime',
        ];
    }
}
