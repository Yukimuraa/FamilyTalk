<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'conversation_id',
    'sender_id',
    'type',
    'body',
    'audio_path',
    'audio_mime_type',
    'audio_duration_ms',
    'audio_size_bytes',
    'source_language',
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

    protected function casts(): array
    {
        return [
            'audio_duration_ms' => 'integer',
            'audio_size_bytes' => 'integer',
        ];
    }
}
