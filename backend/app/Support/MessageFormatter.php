<?php

namespace App\Support;

use App\Models\Message;
use App\Models\User;
use Illuminate\Support\Str;

class MessageFormatter
{
    /**
     * Format a message for API responses while hiding unsent content and private paths.
     *
     * @return array<string, mixed>
     */
    public static function format(Message $message, ?User $viewer = null): array
    {
        $type = $message->type ?: 'text';
        $isUnsent = $message->isUnsent();
        $replyToPayload = self::formatReplyTo($message, $viewer);

        if ($isUnsent) {
            return [
                'id' => $message->id,
                'conversation_id' => $message->conversation_id,
                'type' => $type,
                'body' => 'This message was unsent.',
                'transcript' => null,
                'detected_language' => null,
                'processing_status' => null,
                'processing_error' => null,
                'translation' => null,
                'translations' => [],
                'is_unsent' => true,
                'unsent_at' => $message->unsent_at?->toIso8601String(),
                'is_pinned' => false,
                'pinned_at' => null,
                'pinned_by' => null,
                'reply_to' => $replyToPayload,
                'my_reaction' => null,
                'reactions' => [],
                'created_at' => $message->created_at?->toIso8601String(),
                'audio' => null,
                'image' => null,
                'sender' => [
                    'id' => $message->sender->id,
                    'name' => $message->sender->name,
                    'preferred_language' => $message->sender->preferred_language,
                ],
            ];
        }

        $translations = $message->relationLoaded('translations')
            ? $message->translations
            : collect();

        $translationMap = [];
        foreach ($translations as $item) {
            $translationMap[$item->target_language] = $item->translated_text;
        }

        $viewerLanguage = $viewer?->preferred_language;
        $viewerTranslation = $viewerLanguage && isset($translationMap[$viewerLanguage])
            ? [
                'target_language' => $viewerLanguage,
                'text' => $translationMap[$viewerLanguage],
            ]
            : null;

        $pinnedBy = $message->relationLoaded('pinnedBy') ? $message->pinnedBy : null;
        $reactionSummary = self::formatReactions($message, $viewer);

        return [
            'id' => $message->id,
            'conversation_id' => $message->conversation_id,
            'type' => $type,
            'body' => $message->body,
            'transcript' => $message->transcript,
            'detected_language' => $message->detected_language,
            'processing_status' => $message->processing_status,
            'processing_error' => $message->processing_error,
            'translation' => $viewerTranslation,
            'translations' => $translationMap,
            'is_unsent' => false,
            'unsent_at' => null,
            'is_pinned' => $message->pinned_at !== null,
            'pinned_at' => $message->pinned_at?->toIso8601String(),
            'pinned_by' => $pinnedBy ? [
                'id' => $pinnedBy->id,
                'name' => $pinnedBy->name,
            ] : null,
            'reply_to' => $replyToPayload,
            'my_reaction' => $reactionSummary['my_reaction'],
            'reactions' => $reactionSummary['reactions'],
            'created_at' => $message->created_at?->toIso8601String(),
            'audio' => $type === 'voice' ? [
                'mime_type' => $message->audio_mime_type,
                'duration_ms' => $message->audio_duration_ms,
                'size_bytes' => $message->audio_size_bytes,
                'url' => "/messages/{$message->id}/audio",
            ] : null,
            'image' => $type === 'image' ? [
                'mime_type' => $message->image_mime_type,
                'size_bytes' => $message->image_size_bytes,
                'url' => "/messages/{$message->id}/image",
            ] : null,
            'sender' => [
                'id' => $message->sender->id,
                'name' => $message->sender->name,
                'preferred_language' => $message->sender->preferred_language,
            ],
        ];
    }

    /**
     * @return array<string, mixed>|null
     */
    private static function formatReplyTo(Message $message, ?User $viewer): ?array
    {
        if (! $message->relationLoaded('replyTo') || $message->replyTo === null) {
            return null;
        }

        $parent = $message->replyTo;
        $parentType = $parent->type ?: 'text';
        $parentDeletedForViewer = $viewer !== null && $parent->isDeletedForUser($viewer->id);

        if ($parent->isUnsent() || $parentDeletedForViewer) {
            return [
                'id' => $parent->id,
                'sender_name' => $parent->sender?->name ?? 'Family member',
                'type' => $parentType,
                'preview' => $parent->isUnsent()
                    ? 'This message was unsent.'
                    : 'Original message unavailable.',
                'is_unsent' => $parent->isUnsent(),
            ];
        }

        $preview = match ($parentType) {
            'voice' => trim((string) $parent->transcript) !== ''
                ? Str::limit(trim((string) $parent->transcript), 120)
                : 'Voice message',
            'image' => trim((string) $parent->body) !== ''
                ? Str::limit(trim((string) $parent->body), 120)
                : 'Photo',
            default => Str::limit(trim((string) $parent->body), 120),
        };

        return [
            'id' => $parent->id,
            'sender_name' => $parent->sender?->name ?? 'Family member',
            'type' => $parentType,
            'preview' => $preview,
            'is_unsent' => false,
        ];
    }

    /**
     * @return array{my_reaction: ?string, reactions: array<int, array{emoji: string, count: int, reacted_by_me: bool}>}
     */
    private static function formatReactions(Message $message, ?User $viewer): array
    {
        $rows = $message->relationLoaded('reactions')
            ? $message->reactions
            : $message->reactions()->get();

        if ($rows->isEmpty()) {
            return [
                'my_reaction' => null,
                'reactions' => [],
            ];
        }

        $viewerId = $viewer?->id;
        $myReaction = null;
        $grouped = [];

        foreach ($rows as $row) {
            $emoji = (string) $row->emoji;
            if (! isset($grouped[$emoji])) {
                $grouped[$emoji] = [
                    'emoji' => $emoji,
                    'count' => 0,
                    'reacted_by_me' => false,
                ];
            }
            $grouped[$emoji]['count']++;
            if ($viewerId !== null && (int) $row->user_id === $viewerId) {
                $grouped[$emoji]['reacted_by_me'] = true;
                $myReaction = $emoji;
            }
        }

        return [
            'my_reaction' => $myReaction,
            'reactions' => array_values($grouped),
        ];
    }
}
