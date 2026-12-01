<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Conversation;
use App\Models\Message;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Gate;

class MessageController extends Controller
{
    public function index(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('view', $conversation);

        $validated = $request->validate([
            'page' => ['sometimes', 'integer', 'min:1'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:50'],
        ]);

        $perPage = (int) ($validated['per_page'] ?? 30);

        $paginator = $conversation->messages()
            ->with('sender:id,name,preferred_language')
            ->orderByDesc('id')
            ->paginate($perPage);

        $items = array_reverse($paginator->items());

        $messages = array_map(fn (Message $message) => $this->formatMessage($message), $items);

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
                'body' => $body,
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

    /**
     * @return array<string, mixed>
     */
    private function formatMessage(Message $message): array
    {
        return [
            'id' => $message->id,
            'conversation_id' => $message->conversation_id,
            'body' => $message->body,
            'created_at' => $message->created_at?->toIso8601String(),
            'sender' => [
                'id' => $message->sender->id,
                'name' => $message->sender->name,
                'preferred_language' => $message->sender->preferred_language,
            ],
        ];
    }
}
