<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Conversation;
use App\Models\FamilyGroup;
use App\Models\Message;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;

class ConversationController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();

        $rows = Conversation::query()
            ->whereHas('familyGroup.members', fn ($query) => $query->where('user_id', $user->id))
            ->with([
                'familyGroup' => fn ($query) => $query->withCount('members'),
            ])
            ->withCount([
                'messages as pinned_messages_count' => fn ($query) => $query
                    ->whereNotNull('pinned_at')
                    ->whereNull('unsent_at')
                    ->whereDoesntHave('deletions', fn ($q) => $q->where('user_id', $user->id)),
            ])
            ->addSelect([
                'visible_latest_message_id' => Message::query()
                    ->select('id')
                    ->whereColumn('conversation_id', 'conversations.id')
                    ->whereDoesntHave('deletions', fn ($q) => $q->where('user_id', $user->id))
                    ->orderByDesc('id')
                    ->limit(1),
            ])
            ->orderByRaw('COALESCE(last_message_at, created_at) DESC')
            ->get();

        $latestIds = $rows
            ->pluck('visible_latest_message_id')
            ->filter()
            ->unique()
            ->values();

        $latestMessages = $latestIds->isEmpty()
            ? collect()
            : Message::query()
                ->whereIn('id', $latestIds)
                ->with('sender:id,name,preferred_language')
                ->get()
                ->keyBy('id');

        $conversations = $rows->map(function (Conversation $conversation) use ($latestMessages) {
            $latestId = $conversation->getAttribute('visible_latest_message_id');
            $latest = $latestId ? $latestMessages->get($latestId) : null;
            $pinnedCount = (int) ($conversation->getAttribute('pinned_messages_count') ?? 0);
            $isUnsent = $latest?->isUnsent() ?? false;

            return [
                'id' => $conversation->id,
                'name' => $conversation->name,
                'family_group_id' => $conversation->family_group_id,
                'family_group_name' => $conversation->familyGroup->name,
                'family_group_avatar_url' => $conversation->familyGroup->avatar_path
                    ? "/family-groups/{$conversation->family_group_id}/avatar"
                    : null,
                'members_count' => $conversation->familyGroup->members_count,
                'pinned_messages_count' => $pinnedCount,
                'last_message_at' => $conversation->last_message_at?->toIso8601String(),
                'created_at' => $conversation->created_at?->toIso8601String(),
                'latest_message' => $latest ? [
                    'id' => $latest->id,
                    'type' => $latest->type ?: 'text',
                    'body' => $isUnsent ? 'This message was unsent.' : $latest->body,
                    'audio_duration_ms' => $isUnsent ? null : $latest->audio_duration_ms,
                    'is_unsent' => $isUnsent,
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
        $avatarUrl = $familyGroup->avatar_path
            ? "/family-groups/{$familyGroup->id}/avatar"
            : null;

        if ($existing) {
            return response()->json([
                'conversation' => [
                    'id' => $existing->id,
                    'name' => $existing->name,
                    'family_group_id' => $existing->family_group_id,
                    'family_group_avatar_url' => $avatarUrl,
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
                'family_group_avatar_url' => $avatarUrl,
            ],
        ], 201);
    }
}
