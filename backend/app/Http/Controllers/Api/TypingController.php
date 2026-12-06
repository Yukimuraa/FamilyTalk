<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Conversation;
use App\Models\UserBlock;
use App\Support\TypingStateStore;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;

class TypingController extends Controller
{
    public function index(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('view', $conversation);

        $viewer = $request->user();
        $excludedIds = UserBlock::blockedOtherIdsFor($viewer->id);

        return response()->json([
            'typing_users' => TypingStateStore::getTypingParticipants(
                $conversation->id,
                $viewer->id,
                $excludedIds
            ),
        ]);
    }

    public function store(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('sendMessage', $conversation);

        $validated = $request->validate([
            'is_typing' => ['sometimes', 'boolean'],
        ]);

        $user = $request->user();
        $isTyping = array_key_exists('is_typing', $validated)
            ? (bool) $validated['is_typing']
            : true;

        if ($isTyping) {
            TypingStateStore::markTyping($conversation, $user);
        } else {
            TypingStateStore::clearTyping($conversation->id, $user->id);
        }

        return response()->json([
            'is_typing' => $isTyping,
        ]);
    }
}
