<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Jobs\ProcessVoiceMessageJob;
use App\Models\Conversation;
use App\Models\Message;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Symfony\Component\HttpFoundation\StreamedResponse;

class MessageController extends Controller
{
    /**
     * Allowed audio MIME types mapped to safe server-controlled extensions
     * and normalized MIME types. Handles Chrome WebM/Opus variations.
     *
     * @var array<string, array{ext: string, mime: string}>
     */
    private const ALLOWED_AUDIO_MIMES = [
        'audio/webm' => ['ext' => 'webm', 'mime' => 'audio/webm'],
        'video/webm' => ['ext' => 'webm', 'mime' => 'audio/webm'],
        'audio/ogg' => ['ext' => 'ogg', 'mime' => 'audio/ogg'],
        'application/ogg' => ['ext' => 'ogg', 'mime' => 'audio/ogg'],
        'audio/mp4' => ['ext' => 'm4a', 'mime' => 'audio/mp4'],
        'audio/x-m4a' => ['ext' => 'm4a', 'mime' => 'audio/mp4'],
        'audio/mpeg' => ['ext' => 'mp3', 'mime' => 'audio/mpeg'],
        'audio/mp3' => ['ext' => 'mp3', 'mime' => 'audio/mpeg'],
        'audio/wav' => ['ext' => 'wav', 'mime' => 'audio/wav'],
        'audio/x-wav' => ['ext' => 'wav', 'mime' => 'audio/wav'],
        'audio/wave' => ['ext' => 'wav', 'mime' => 'audio/wav'],
    ];

    public function index(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('view', $conversation);

        $validated = $request->validate([
            'page' => ['sometimes', 'integer', 'min:1'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:50'],
        ]);

        $perPage = (int) ($validated['per_page'] ?? 30);

        $paginator = $conversation->messages()
            ->with(['sender:id,name,preferred_language', 'translations'])
            ->orderByDesc('id')
            ->paginate($perPage);

        $items = array_reverse($paginator->items());
        $viewer = $request->user();

        $messages = array_map(
            fn (Message $message) => $this->formatMessage($message, $viewer),
            $items
        );

        return response()->json([
            'conversation' => [
                'id' => $conversation->id,
                'name' => $conversation->name,
                'family_group_id' => $conversation->family_group_id,
            ],
            'messages' => $messages,
            'meta' => [
                'current_page' => $paginator->currentPage(),
                'last_page' => $paginator->lastPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
                'has_more' => $paginator->hasMorePages(),
            ],
        ]);
    }

    public function store(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('sendMessage', $conversation);

        $validated = $request->validate([
            'body' => ['required', 'string', 'max:2000'],
        ]);

        $body = trim($validated['body']);
        if ($body === '') {
            return response()->json([
                'message' => 'Message cannot be empty.',
                'errors' => ['body' => ['Message cannot be empty.']],
            ], 422);
        }

        $user = $request->user();

        $message = DB::transaction(function () use ($conversation, $user, $body) {
            $message = Message::create([
                'conversation_id' => $conversation->id,
                'sender_id' => $user->id,
                'type' => 'text',
                'body' => $body,
                'source_language' => $user->preferred_language,
            ]);

            $conversation->update([
                'last_message_at' => $message->created_at,
            ]);

            return $message->load('sender:id,name,preferred_language');
        });

        return response()->json([
            'message' => $this->formatMessage($message),
        ], 201);
    }

    public function storeVoice(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('sendMessage', $conversation);

        $validated = $request->validate([
            'audio' => ['required', 'file', 'max:10240'], // 10 MB max
            'duration_ms' => ['required', 'integer', 'min:500', 'max:180000'],
        ]);

        $file = $request->file('audio');
        $detectedMime = strtolower(trim(explode(';', (string) $file->getMimeType())[0]));
        $clientMime = strtolower(trim(explode(';', (string) $file->getClientMimeType())[0]));

        $resolved = self::ALLOWED_AUDIO_MIMES[$detectedMime]
            ?? ($detectedMime === 'application/octet-stream'
                ? (self::ALLOWED_AUDIO_MIMES[$clientMime] ?? null)
                : null);

        if ($resolved === null) {
            return response()->json([
                'message' => 'Unsupported audio format. Please record a WebM, Ogg, M4A, MP3, or WAV clip.',
                'errors' => [
                    'audio' => ['Unsupported audio format.'],
                ],
            ], 422);
        }

        $user = $request->user();
        $directory = "voice_messages/{$conversation->id}";
        $filename = Str::uuid()->toString().'.'.$resolved['ext'];
        $storedPath = Storage::disk('local')->putFileAs($directory, $file, $filename);

        if ($storedPath === false) {
            return response()->json([
                'message' => 'Unable to store voice recording. Please try again.',
            ], 500);
        }

        $sizeBytes = (int) ($file->getSize() ?? Storage::disk('local')->size($storedPath));
        $durationMs = (int) $validated['duration_ms'];

        $message = DB::transaction(function () use (
            $conversation,
            $user,
            $storedPath,
            $resolved,
            $durationMs,
            $sizeBytes
        ) {
            $message = Message::create([
                'conversation_id' => $conversation->id,
                'sender_id' => $user->id,
                'type' => 'voice',
                'body' => null,
                'audio_path' => $storedPath,
                'audio_mime_type' => $resolved['mime'],
                'audio_duration_ms' => $durationMs,
                'audio_size_bytes' => $sizeBytes,
                'source_language' => $user->preferred_language,
                'processing_status' => 'pending',
            ]);

            $conversation->update([
                'last_message_at' => $message->created_at,
            ]);

            return $message->load(['sender:id,name,preferred_language', 'translations']);
        });

        ProcessVoiceMessageJob::dispatch($message->id);

        return response()->json([
            'message' => $this->formatMessage($message, $user),
        ], 201);
    }

    public function retryProcessing(Request $request, Message $message): JsonResponse
    {
        Gate::authorize('view', $message->conversation);

        if ($message->type !== 'voice') {
            return response()->json([
                'message' => 'Only voice messages can be transcribed or translated.',
            ], 422);
        }

        $message->update([
            'processing_status' => 'pending',
            'processing_error' => null,
        ]);

        ProcessVoiceMessageJob::dispatch($message->id);

        $message->load(['sender:id,name,preferred_language', 'translations']);

        return response()->json([
            'message' => $this->formatMessage($message, $request->user()),
        ], 202);
    }

    public function streamAudio(Message $message): StreamedResponse|JsonResponse
    {
        Gate::authorize('view', $message->conversation);

        if ($message->type !== 'voice' || ! $message->audio_path) {
            return response()->json([
                'message' => 'Voice recording not found.',
            ], 404);
        }

        $disk = Storage::disk('local');
        if (! $disk->exists($message->audio_path)) {
            return response()->json([
                'message' => 'Voice recording file is unavailable.',
            ], 404);
        }

        $fullPath = $disk->path($message->audio_path);
        $mimeType = $message->audio_mime_type ?: 'audio/webm';
        $size = filesize($fullPath);

        return response()->stream(function () use ($fullPath) {
            $stream = fopen($fullPath, 'rb');
            if ($stream !== false) {
                fpassthru($stream);
                fclose($stream);
            }
        }, 200, [
            'Content-Type' => $mimeType,
            'Content-Length' => $size !== false ? (string) $size : '0',
            'Cache-Control' => 'private, no-store',
        ]);
    }

    /**
     * @return array<string, mixed>
     */
    private function formatMessage(Message $message, ?User $viewer = null): array
    {
        $type = $message->type ?: 'text';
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
            'created_at' => $message->created_at?->toIso8601String(),
            'audio' => $type === 'voice' ? [
                'mime_type' => $message->audio_mime_type,
                'duration_ms' => $message->audio_duration_ms,
                'size_bytes' => $message->audio_size_bytes,
                'url' => "/messages/{$message->id}/audio",
            ] : null,
            'sender' => [
                'id' => $message->sender->id,
                'name' => $message->sender->name,
                'preferred_language' => $message->sender->preferred_language,
            ],
        ];
    }
}
