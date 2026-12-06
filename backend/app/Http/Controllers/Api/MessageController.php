<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Jobs\ProcessVoiceMessageJob;
use App\Models\Conversation;
use App\Models\Message;
use App\Models\MessageDeletion;
use App\Models\User;
use App\Models\UserBlock;
use App\Support\MessageFormatter;
use App\Support\TypingStateStore;
use Carbon\Carbon;
use Illuminate\Http\Exceptions\HttpResponseException;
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

    /**
     * Allowed image MIME types mapped to safe server-controlled extensions
     * and normalized MIME types.
     *
     * @var array<string, array{ext: string, mime: string}>
     */
    private const ALLOWED_IMAGE_MIMES = [
        'image/jpeg' => ['ext' => 'jpg', 'mime' => 'image/jpeg'],
        'image/jpg' => ['ext' => 'jpg', 'mime' => 'image/jpeg'],
        'image/png' => ['ext' => 'png', 'mime' => 'image/png'],
        'image/webp' => ['ext' => 'webp', 'mime' => 'image/webp'],
    ];

    public function index(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('view', $conversation);

        $validated = $request->validate([
            'page' => ['sometimes', 'integer', 'min:1'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:50'],
        ]);

        $perPage = (int) ($validated['per_page'] ?? 30);
        $viewer = $request->user();
        $serverTime = now()->toIso8601String();

        $paginator = $conversation->messages()
            ->whereDoesntHave('deletions', fn ($q) => $q->where('user_id', $viewer->id))
            ->with(['sender:id,name,preferred_language', 'translations', 'pinnedBy:id,name', 'replyTo.sender:id,name', 'reactions'])
            ->orderByDesc('id')
            ->paginate($perPage);

        $items = array_reverse($paginator->items());

        $messages = array_map(
            fn (Message $message) => $this->formatMessage($message, $viewer),
            $items
        );

        $pinnedMessages = $conversation->messages()
            ->whereNotNull('pinned_at')
            ->whereNull('unsent_at')
            ->whereDoesntHave('deletions', fn ($q) => $q->where('user_id', $viewer->id))
            ->with(['sender:id,name,preferred_language', 'translations', 'pinnedBy:id,name', 'replyTo.sender:id,name', 'reactions'])
            ->orderByDesc('pinned_at')
            ->orderByDesc('id')
            ->get()
            ->map(fn (Message $message) => $this->formatMessage($message, $viewer))
            ->values()
            ->all();

        return response()->json([
            'conversation' => [
                'id' => $conversation->id,
                'name' => $conversation->name,
                'family_group_id' => $conversation->family_group_id,
                'members_count' => $conversation->familyGroup->members()->count(),
            ],
            'messages' => $messages,
            'pinned_messages' => $pinnedMessages,
            'server_time' => $serverTime,
            'meta' => [
                'current_page' => $paginator->currentPage(),
                'last_page' => $paginator->lastPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
                'has_more' => $paginator->hasMorePages(),
            ],
        ]);
    }

    public function sync(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('view', $conversation);

        $validated = $request->validate([
            'after_id' => ['nullable', 'integer', 'min:0'],
            'updated_since' => ['nullable', 'date'],
        ]);

        $viewer = $request->user();
        $afterId = (int) ($validated['after_id'] ?? 0);
        $updatedSince = isset($validated['updated_since'])
            ? Carbon::parse($validated['updated_since'])->subSecond()
            : null;
        $serverTime = now()->toIso8601String();

        $changed = $conversation->messages()
            ->whereDoesntHave('deletions', fn ($q) => $q->where('user_id', $viewer->id))
            ->where(function ($q) use ($afterId, $updatedSince) {
                $q->where('id', '>', $afterId);
                if ($updatedSince !== null) {
                    $q->orWhere('updated_at', '>=', $updatedSince);
                }
            })
            ->with(['sender:id,name,preferred_language', 'translations', 'pinnedBy:id,name', 'replyTo.sender:id,name', 'reactions'])
            ->orderBy('id')
            ->limit(100)
            ->get()
            ->map(fn (Message $message) => $this->formatMessage($message, $viewer))
            ->values()
            ->all();

        $deletedMessageIds = MessageDeletion::query()
            ->where('user_id', $viewer->id)
            ->whereHas('message', fn ($q) => $q->where('conversation_id', $conversation->id))
            ->when(
                $updatedSince !== null,
                fn ($q) => $q->where('created_at', '>=', $updatedSince)
            )
            ->pluck('message_id')
            ->map(fn ($id) => (int) $id)
            ->values()
            ->all();

        $pinnedMessages = $conversation->messages()
            ->whereNotNull('pinned_at')
            ->whereNull('unsent_at')
            ->whereDoesntHave('deletions', fn ($q) => $q->where('user_id', $viewer->id))
            ->with(['sender:id,name,preferred_language', 'translations', 'pinnedBy:id,name', 'replyTo.sender:id,name', 'reactions'])
            ->orderByDesc('pinned_at')
            ->orderByDesc('id')
            ->get()
            ->map(fn (Message $message) => $this->formatMessage($message, $viewer))
            ->values()
            ->all();

        $latestMessageId = $conversation->messages()
            ->whereDoesntHave('deletions', fn ($q) => $q->where('user_id', $viewer->id))
            ->max('id');

        return response()->json([
            'messages' => $changed,
            'deleted_message_ids' => $deletedMessageIds,
            'pinned_messages' => $pinnedMessages,
            'typing_users' => TypingStateStore::getTypingParticipants(
                $conversation->id,
                $viewer->id,
                UserBlock::blockedOtherIdsFor($viewer->id)
            ),
            'server_time' => $serverTime,
            'latest_message_id' => $latestMessageId !== null ? (int) $latestMessageId : null,
        ]);
    }

    public function store(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('sendMessage', $conversation);

        $validated = $request->validate([
            'body' => ['required', 'string', 'max:2000'],
            'reply_to_message_id' => ['nullable', 'integer'],
        ]);

        $body = trim($validated['body']);
        if ($body === '') {
            return response()->json([
                'message' => 'Message cannot be empty.',
                'errors' => ['body' => ['Message cannot be empty.']],
            ], 422);
        }

        $user = $request->user();
        $replyToId = $this->resolveReplyToId($conversation, $validated['reply_to_message_id'] ?? null, $user->id);

        $message = DB::transaction(function () use ($conversation, $user, $body, $replyToId) {
            $message = Message::create([
                'conversation_id' => $conversation->id,
                'sender_id' => $user->id,
                'reply_to_message_id' => $replyToId,
                'type' => 'text',
                'body' => $body,
                'source_language' => $user->preferred_language,
            ]);

            $conversation->update([
                'last_message_at' => $message->created_at,
            ]);

            return $message->load(['sender:id,name,preferred_language', 'pinnedBy:id,name', 'replyTo.sender:id,name', 'reactions']);
        });

        TypingStateStore::clearTyping($conversation->id, $user->id);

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
            'reply_to_message_id' => ['nullable', 'integer'],
        ]);

        $user = $request->user();
        $replyToId = $this->resolveReplyToId($conversation, $validated['reply_to_message_id'] ?? null, $user->id);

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
            $sizeBytes,
            $replyToId
        ) {
            $message = Message::create([
                'conversation_id' => $conversation->id,
                'sender_id' => $user->id,
                'reply_to_message_id' => $replyToId,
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

            return $message->load(['sender:id,name,preferred_language', 'translations', 'pinnedBy:id,name', 'replyTo.sender:id,name', 'reactions']);
        });

        ProcessVoiceMessageJob::dispatch($message->id);
        TypingStateStore::clearTyping($conversation->id, $user->id);

        return response()->json([
            'message' => $this->formatMessage($message, $user),
        ], 201);
    }

    public function storeImage(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('sendMessage', $conversation);

        $validated = $request->validate([
            'image' => ['required', 'file', 'max:10240'], // 10 MB max
            'body' => ['nullable', 'string', 'max:2000'],
            'reply_to_message_id' => ['nullable', 'integer'],
        ], [
            'image.required' => 'Please select an image to send.',
            'image.file' => 'Invalid image upload.',
            'image.max' => 'Images must be 10 MB or smaller.',
        ]);

        $user = $request->user();
        $replyToId = $this->resolveReplyToId($conversation, $validated['reply_to_message_id'] ?? null, $user->id);

        $file = $request->file('image');
        if ($file === null || ! $file->isValid()) {
            return response()->json([
                'message' => 'Image upload failed before reaching the server. Please try again.',
                'errors' => ['image' => ['Upload failed.']],
            ], 422);
        }

        $detectedMime = strtolower(trim(explode(';', (string) $file->getMimeType())[0]));
        $resolved = self::ALLOWED_IMAGE_MIMES[$detectedMime] ?? null;

        if ($resolved === null) {
            return response()->json([
                'message' => 'Unsupported image format. Please send a JPG, PNG, or WebP image.',
                'errors' => [
                    'image' => ['Unsupported image format.'],
                ],
            ], 422);
        }

        $directory = "image_messages/{$conversation->id}";
        $filename = Str::uuid()->toString().'.'.$resolved['ext'];
        $storedPath = Storage::disk('local')->putFileAs($directory, $file, $filename);

        if ($storedPath === false) {
            return response()->json([
                'message' => 'Unable to store image. Please try again.',
            ], 500);
        }

        $sizeBytes = (int) ($file->getSize() ?? Storage::disk('local')->size($storedPath));
        $caption = isset($validated['body']) ? trim((string) $validated['body']) : '';

        $message = DB::transaction(function () use (
            $conversation,
            $user,
            $storedPath,
            $resolved,
            $sizeBytes,
            $caption,
            $replyToId
        ) {
            $message = Message::create([
                'conversation_id' => $conversation->id,
                'sender_id' => $user->id,
                'reply_to_message_id' => $replyToId,
                'type' => 'image',
                'body' => $caption !== '' ? $caption : null,
                'image_path' => $storedPath,
                'image_mime_type' => $resolved['mime'],
                'image_size_bytes' => $sizeBytes,
                'source_language' => $user->preferred_language,
            ]);

            $conversation->update([
                'last_message_at' => $message->created_at,
            ]);

            return $message->load(['sender:id,name,preferred_language', 'translations', 'pinnedBy:id,name', 'replyTo.sender:id,name', 'reactions']);
        });

        TypingStateStore::clearTyping($conversation->id, $user->id);

        return response()->json([
            'message' => $this->formatMessage($message, $user),
        ], 201);
    }

    public function streamImage(Request $request, Message $message): StreamedResponse|JsonResponse
    {
        Gate::authorize('view', $message->conversation);

        if (
            $message->isUnsent()
            || $message->isDeletedForUser($request->user()->id)
            || $message->type !== 'image'
            || ! $message->image_path
        ) {
            return response()->json([
                'message' => 'Image not found.',
            ], 404);
        }

        $disk = Storage::disk('local');
        if (! $disk->exists($message->image_path)) {
            return response()->json([
                'message' => 'Image file is unavailable.',
            ], 404);
        }

        $fullPath = $disk->path($message->image_path);
        $mimeType = $message->image_mime_type ?: 'image/jpeg';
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

    public function retryProcessing(Request $request, Message $message): JsonResponse
    {
        Gate::authorize('view', $message->conversation);

        if ($message->isUnsent() || $message->isDeletedForUser($request->user()->id)) {
            return response()->json([
                'message' => 'Cannot process an unsent or deleted message.',
            ], 422);
        }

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

        $message->load(['sender:id,name,preferred_language', 'translations', 'pinnedBy:id,name', 'replyTo.sender:id,name', 'reactions']);

        return response()->json([
            'message' => $this->formatMessage($message, $request->user()),
        ], 202);
    }

    public function streamAudio(Request $request, Message $message): StreamedResponse|JsonResponse
    {
        Gate::authorize('view', $message->conversation);

        if (
            $message->isUnsent()
            || $message->isDeletedForUser($request->user()->id)
            || $message->type !== 'voice'
            || ! $message->audio_path
        ) {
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

    private function resolveReplyToId(Conversation $conversation, mixed $rawId, int $userId): ?int
    {
        if ($rawId === null || $rawId === '') {
            return null;
        }

        $target = Message::find((int) $rawId);

        if (! $target || $target->conversation_id !== $conversation->id) {
            throw new HttpResponseException(response()->json([
                'message' => 'The replied-to message is not available in this conversation.',
                'errors' => [
                    'reply_to_message_id' => ['The replied-to message is not available in this conversation.'],
                ],
            ], 422));
        }

        if ($target->isUnsent() || $target->isDeletedForUser($userId)) {
            throw new HttpResponseException(response()->json([
                'message' => 'Cannot reply to an unsent or unavailable message.',
                'errors' => [
                    'reply_to_message_id' => ['Cannot reply to an unsent or unavailable message.'],
                ],
            ], 422));
        }

        return $target->id;
    }

    /**
     * @return array<string, mixed>
     */
    private function formatMessage(Message $message, ?User $viewer = null): array
    {
        return MessageFormatter::format($message, $viewer);
    }
}
