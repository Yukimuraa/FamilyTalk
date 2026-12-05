<?php

namespace App\Http\Controllers\Api;

use App\Contracts\TranslationService;
use App\Http\Controllers\Controller;
use App\Models\Conversation;
use App\Models\Message;
use App\Models\MessageDeletion;
use App\Models\MessageReaction;
use App\Models\MessageReminder;
use App\Models\MessageReport;
use App\Models\MessageTranslation;
use App\Support\MessageFormatter;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

class MessageActionController extends Controller
{
    private const REPORT_REASONS = [
        'spam',
        'harassment',
        'hate_speech',
        'inappropriate',
        'misinformation',
        'other',
    ];

    public function pin(Request $request, Message $message): JsonResponse
    {
        Gate::authorize('view', $message->conversation);
        $user = $request->user();

        if ($message->isUnsent() || $message->isDeletedForUser($user->id)) {
            return response()->json([
                'message' => 'Unavailable messages cannot be pinned.',
            ], 422);
        }

        if ($message->isPinned()) {
            return response()->json([
                'message' => 'Message is already pinned.',
            ], 422);
        }

        $message->update([
            'pinned_at' => now(),
            'pinned_by_id' => $user->id,
        ]);

        $message->load([
            'sender:id,name,preferred_language',
            'translations',
            'pinnedBy:id,name',
            'replyTo.sender:id,name',
            'reactions',
        ]);

        return response()->json([
            'message' => MessageFormatter::format($message, $user),
        ]);
    }

    public function unpin(Request $request, Message $message): JsonResponse
    {
        Gate::authorize('view', $message->conversation);
        $user = $request->user();

        if (! $message->isPinned()) {
            return response()->json([
                'message' => 'Message is not pinned.',
            ], 422);
        }

        $message->update([
            'pinned_at' => null,
            'pinned_by_id' => null,
        ]);

        $message->load([
            'sender:id,name,preferred_language',
            'translations',
            'pinnedBy:id,name',
            'replyTo.sender:id,name',
            'reactions',
        ]);

        return response()->json([
            'message' => MessageFormatter::format($message, $user),
        ]);
    }

    public function destroy(Request $request, Message $message): JsonResponse
    {
        Gate::authorize('view', $message->conversation);

        MessageDeletion::firstOrCreate([
            'message_id' => $message->id,
            'user_id' => $request->user()->id,
        ]);

        return response()->json([
            'message' => 'Message deleted for you.',
            'deleted_message_id' => $message->id,
        ]);
    }

    public function unsend(Request $request, Message $message): JsonResponse
    {
        Gate::authorize('view', $message->conversation);
        $user = $request->user();

        if ($message->sender_id !== $user->id) {
            return response()->json([
                'message' => 'Only the original sender can unsend this message.',
            ], 403);
        }

        if ($message->isUnsent()) {
            return response()->json([
                'message' => 'This message was already unsent.',
            ], 422);
        }

        $windowMinutes = max(1, (int) config('familytalk.unsend_window_minutes', 15));
        if ($message->created_at !== null && $message->created_at->diffInMinutes(now()) >= $windowMinutes) {
            return response()->json([
                'message' => "Messages can only be unsent within {$windowMinutes} minutes.",
            ], 422);
        }

        $audioPath = null;
        $imagePath = null;
        $alreadyUnsent = false;

        DB::transaction(function () use ($message, &$audioPath, &$imagePath, &$alreadyUnsent) {
            $locked = Message::query()->whereKey($message->id)->lockForUpdate()->first();
            if (! $locked || $locked->isUnsent()) {
                $alreadyUnsent = true;
                return;
            }

            $audioPath = $locked->audio_path;
            $imagePath = $locked->image_path;
            $locked->translations()->delete();
            $locked->reactions()->delete();
            $locked->update([
                'body' => null,
                'transcript' => null,
                'detected_language' => null,
                'processing_status' => null,
                'processing_error' => null,
                'processed_at' => null,
                'audio_path' => null,
                'audio_mime_type' => null,
                'audio_duration_ms' => null,
                'audio_size_bytes' => null,
                'image_path' => null,
                'image_mime_type' => null,
                'image_size_bytes' => null,
                'pinned_at' => null,
                'pinned_by_id' => null,
                'unsent_at' => now(),
            ]);
        });

        if ($alreadyUnsent) {
            return response()->json([
                'message' => 'This message was already unsent.',
            ], 422);
        }

        $message->refresh();

        if ($audioPath) {
            Storage::disk('local')->delete($audioPath);
        }
        if ($imagePath) {
            Storage::disk('local')->delete($imagePath);
        }

        $message->load([
            'sender:id,name,preferred_language',
            'replyTo.sender:id,name',
        ]);

        return response()->json([
            'message' => MessageFormatter::format($message, $user),
        ]);
    }

    public function forward(
        Request $request,
        Message $message,
        TranslationService $translator,
    ): JsonResponse {
        Gate::authorize('view', $message->conversation);
        $user = $request->user();

        $validated = $request->validate([
            'destination_conversation_id' => ['required', 'integer', 'exists:conversations,id'],
        ]);

        $destination = Conversation::findOrFail((int) $validated['destination_conversation_id']);
        Gate::authorize('sendMessage', $destination);

        if ($message->isUnsent() || $message->isDeletedForUser($user->id)) {
            return response()->json([
                'message' => 'This message cannot be forwarded.',
            ], 422);
        }

        $disk = Storage::disk('local');
        $newAudioPath = null;
        $newImagePath = null;

        if ($message->type === 'voice') {
            if (! $message->audio_path || ! $disk->exists($message->audio_path)) {
                return response()->json([
                    'message' => 'Voice recording file is unavailable to forward.',
                ], 404);
            }

            $ext = pathinfo($message->audio_path, PATHINFO_EXTENSION) ?: 'webm';
            $newAudioPath = "voice_messages/{$destination->id}/".Str::uuid()->toString().".{$ext}";
            if (! $disk->copy($message->audio_path, $newAudioPath)) {
                return response()->json([
                    'message' => 'Unable to copy voice recording for forwarding.',
                ], 500);
            }
        } elseif ($message->type === 'image') {
            if (! $message->image_path || ! $disk->exists($message->image_path)) {
                return response()->json([
                    'message' => 'Image file is unavailable to forward.',
                ], 404);
            }

            $ext = pathinfo($message->image_path, PATHINFO_EXTENSION) ?: 'jpg';
            $newImagePath = "image_messages/{$destination->id}/".Str::uuid()->toString().".{$ext}";
            if (! $disk->copy($message->image_path, $newImagePath)) {
                return response()->json([
                    'message' => 'Unable to copy image for forwarding.',
                ], 500);
            }
        }

        $translationsToPersist = [];
        if ($message->type === 'voice' && $message->processing_status === 'completed') {
            $message->loadMissing('translations');
            foreach ($message->translations as $translation) {
                $translationsToPersist[$translation->target_language] = [
                    'translated_text' => $translation->translated_text,
                    'provider' => $translation->provider,
                ];
            }

            $transcript = trim((string) $message->transcript);
            if ($transcript !== '') {
                $sourceLang = $message->detected_language ?: ($message->source_language ?: 'mixed');
                $destLanguages = $destination->familyGroup?->users()
                    ->pluck('preferred_language')
                    ->filter(fn ($lang) => in_array($lang, ['en', 'fil', 'hil'], true))
                    ->unique()
                    ->values()
                    ->all() ?? [];

                foreach ($destLanguages as $targetLang) {
                    if ($targetLang === $sourceLang || isset($translationsToPersist[$targetLang])) {
                        continue;
                    }
                    try {
                        $generated = $translator->translate($transcript, $sourceLang, $targetLang);
                        $translationsToPersist[$targetLang] = [
                            'translated_text' => $generated->translatedText,
                            'provider' => $generated->model,
                        ];
                    } catch (\Throwable) {
                        // Preserve forwarding even if on-demand translation fails transiently.
                    }
                }
            }
        }

        try {
            $forwarded = DB::transaction(function () use (
                $message,
                $destination,
                $user,
                $newAudioPath,
                $newImagePath,
                $translationsToPersist
            ) {
                $created = Message::create([
                    'conversation_id' => $destination->id,
                    'sender_id' => $user->id,
                    'type' => $message->type ?: 'text',
                    'body' => $message->body,
                    'transcript' => $message->transcript,
                    'audio_path' => $newAudioPath,
                    'audio_mime_type' => $message->audio_mime_type,
                    'audio_duration_ms' => $message->audio_duration_ms,
                    'audio_size_bytes' => $message->audio_size_bytes,
                    'image_path' => $newImagePath,
                    'image_mime_type' => $message->image_mime_type,
                    'image_size_bytes' => $message->image_size_bytes,
                    'source_language' => $message->source_language,
                    'detected_language' => $message->detected_language,
                    'processing_status' => $message->processing_status,
                    'processed_at' => $message->processed_at,
                ]);

                foreach ($translationsToPersist as $targetLang => $item) {
                    MessageTranslation::updateOrCreate(
                        [
                            'message_id' => $created->id,
                            'target_language' => $targetLang,
                        ],
                        [
                            'translated_text' => $item['translated_text'],
                            'provider' => $item['provider'],
                        ]
                    );
                }

                $destination->update([
                    'last_message_at' => $created->created_at,
                ]);

                return $created->load([
                    'sender:id,name,preferred_language',
                    'translations',
                    'pinnedBy:id,name',
                    'replyTo.sender:id,name',
                ]);
            });
        } catch (\Throwable $e) {
            if ($newAudioPath) {
                $disk->delete($newAudioPath);
            }
            if ($newImagePath) {
                $disk->delete($newImagePath);
            }
            throw $e;
        }

        return response()->json([
            'message' => MessageFormatter::format($forwarded, $user),
        ], 201);
    }

    public function report(Request $request, Message $message): JsonResponse
    {
        Gate::authorize('view', $message->conversation);
        $user = $request->user();

        if ($message->isUnsent() || $message->isDeletedForUser($user->id)) {
            return response()->json([
                'message' => 'Unavailable messages cannot be reported.',
            ], 422);
        }

        $validated = $request->validate([
            'reason' => ['required', 'string', 'in:'.implode(',', self::REPORT_REASONS)],
            'details' => ['nullable', 'string', 'max:1000'],
        ]);

        $alreadyReported = MessageReport::query()
            ->where('message_id', $message->id)
            ->where('reporter_id', $user->id)
            ->exists();

        if ($alreadyReported) {
            return response()->json([
                'message' => 'You have already reported this message.',
            ], 422);
        }

        $report = MessageReport::create([
            'message_id' => $message->id,
            'reporter_id' => $user->id,
            'reason' => $validated['reason'],
            'details' => isset($validated['details']) ? trim($validated['details']) : null,
        ]);

        return response()->json([
            'report' => [
                'id' => $report->id,
                'message_id' => $report->message_id,
                'reason' => $report->reason,
                'created_at' => $report->created_at?->toIso8601String(),
            ],
        ], 201);
    }

    public function storeReminder(Request $request, Message $message): JsonResponse
    {
        Gate::authorize('view', $message->conversation);
        $user = $request->user();

        if ($message->isUnsent() || $message->isDeletedForUser($user->id)) {
            return response()->json([
                'message' => 'Unavailable messages cannot have reminders.',
            ], 422);
        }

        $validated = $request->validate([
            'remind_at' => ['required', 'date', 'after:now'],
            'note' => ['nullable', 'string', 'max:500'],
        ]);

        $reminder = MessageReminder::create([
            'message_id' => $message->id,
            'user_id' => $user->id,
            'remind_at' => $validated['remind_at'],
            'note' => isset($validated['note']) ? trim($validated['note']) : null,
        ]);

        return response()->json([
            'reminder' => [
                'id' => $reminder->id,
                'message_id' => $reminder->message_id,
                'remind_at' => $reminder->remind_at?->toIso8601String(),
                'note' => $reminder->note,
                'created_at' => $reminder->created_at?->toIso8601String(),
            ],
        ], 201);
    }

    public function toggleReaction(Request $request, Message $message): JsonResponse
    {
        Gate::authorize('view', $message->conversation);
        $user = $request->user();

        if ($message->isUnsent() || $message->isDeletedForUser($user->id)) {
            return response()->json([
                'message' => 'Unavailable messages cannot be reacted to.',
            ], 422);
        }

        $validated = $request->validate([
            'emoji' => ['required', 'string', 'max:32'],
        ]);

        $emoji = trim($validated['emoji']);
        if ($emoji === '' || preg_match('/[\s\p{Cc}]/u', $emoji)) {
            return response()->json([
                'message' => 'Please provide a valid emoji.',
                'errors' => ['emoji' => ['Please provide a valid emoji.']],
            ], 422);
        }

        DB::transaction(function () use ($message, $user, $emoji) {
            $existing = MessageReaction::query()
                ->where('message_id', $message->id)
                ->where('user_id', $user->id)
                ->lockForUpdate()
                ->first();

            if (! $existing) {
                MessageReaction::create([
                    'message_id' => $message->id,
                    'user_id' => $user->id,
                    'emoji' => $emoji,
                ]);
            } elseif ($existing->emoji === $emoji) {
                $existing->delete();
            } else {
                $existing->update(['emoji' => $emoji]);
            }

            $message->touch();
        });

        $message->load([
            'sender:id,name,preferred_language',
            'translations',
            'pinnedBy:id,name',
            'replyTo.sender:id,name',
            'reactions',
        ]);

        return response()->json([
            'message' => MessageFormatter::format($message, $user),
        ]);
    }
}
