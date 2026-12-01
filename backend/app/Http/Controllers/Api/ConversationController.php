<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Conversation;
use App\Models\FamilyGroup;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;

class ConversationController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();

        $conversations = Conversation::query()
            ->whereHas('familyGroup.members', fn ($query) => $query->where('user_id', $user->id))
            ->with([
                'familyGroup' => fn ($query) => $query->withCount('members'),
                'latestMessage.sender:id,name,preferred_language',
            ])
            ->orderByRaw('COALESCE(last_message_at, created_at) DESC')
            ->get()
            ->map(function (Conversation $conversation) {
                $latest = $conversation->latestMessage;

                return [
                    'id' => $conversation->id,
                    'name' => $conversation->name,
                    'family_group_id' => $conversation->family_group_id,
                    'family_group_name' => $conversation->familyGroup->name,
                    'members_count' => $conversation->familyGroup->members_count,
                    'last_message_at' => $conversation->last_message_at?->toIso8601String(),
                    'created_at' => $conversation->created_at?->toIso8601String(),
                    'latest_message' => $latest ? [
                        'id' => $latest->id,
                        'type' => $latest->type ?: 'text',
                        'body' => $latest->body,
                        'audio_duration_ms' => $latest->audio_duration_ms,
                        'created_at' => $latest->created_at?->toIso8601String(),
                        'sender' => [
                            'id' => $latest->sender->id,
                            'name' => $latest->sender->name,
                            'preferred_language' => $latest->sender->preferred_language,
                        ],
                    ] : null,
                ];
            });

        return response()->json([
            'conversations' => $conversations,
        ]);
    }

    public function storeForGroup(FamilyGroup $familyGroup): JsonResponse
    {
        Gate::authorize('view', $familyGroup);

        $existing = $familyGroup->conversation;
        if ($existing) {
            return response()->json([
                'conversation' => [
                    'id' => $existing->id,
                    'name' => $existing->name,
                    'family_group_id' => $existing->family_group_id,
                ],
            ]);
        }

        $conversation = Conversation::create([
            'family_group_id' => $familyGroup->id,
            'name' => $familyGroup->name,
        ]);

        return response()->json([
            'conversation' => [
                'id' => $conversation->id,
                'name' => $conversation->name,
                'family_group_id' => $conversation->family_group_id,
            ],
        ], 201);
    }
}
