<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Conversation;
use App\Models\FamilyGroup;
use App\Models\FamilyGroupMember;
use App\Models\Message;
use App\Models\UserBlock;
use App\Support\TypingStateStore;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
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
                'last_read_message_id' => FamilyGroupMember::query()
                    ->select('last_read_message_id')
                    ->whereColumn('family_group_id', 'conversations.family_group_id')
                    ->where('user_id', $user->id)
                    ->limit(1),
                'unread_count' => Message::query()
                    ->selectRaw('COUNT(*)')
                    ->whereColumn('messages.conversation_id', 'conversations.id')
                    ->where('messages.sender_id', '!=', $user->id)
                    ->whereNull('messages.unsent_at')
                    ->whereDoesntHave('deletions', fn ($q) => $q->where('user_id', $user->id))
                    ->whereRaw(
                        'messages.id > COALESCE((SELECT fgm.last_read_message_id FROM family_group_members fgm WHERE fgm.family_group_id = conversations.family_group_id AND fgm.user_id = ? LIMIT 1), 0)',
                        [$user->id]
                    ),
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

        $blockedIds = UserBlock::blockedOtherIdsFor($user->id);

        $conversations = $rows->map(function (Conversation $conversation) use ($latestMessages, $user, $blockedIds) {
            $latestId = $conversation->getAttribute('visible_latest_message_id');
            $latest = $latestId ? $latestMessages->get($latestId) : null;
            $pinnedCount = (int) ($conversation->getAttribute('pinned_messages_count') ?? 0);
            $isUnsent = $latest?->isUnsent() ?? false;
            $lastReadId = $conversation->getAttribute('last_read_message_id');
            $lastReadInt = $lastReadId !== null ? (int) $lastReadId : null;
            $unreadCount = (int) ($conversation->getAttribute('unread_count') ?? 0);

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
                'unread_count' => $unreadCount,
                'last_read_message_id' => $lastReadInt,
                'typing_users' => TypingStateStore::getTypingParticipants(
                    $conversation->id,
                    $user->id,
                    $blockedIds
                ),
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
            'server_time' => now()->toIso8601String(),
        ]);
    }

    public function markAsRead(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('view', $conversation);

        $validated = $request->validate([
            'last_read_message_id' => ['nullable', 'integer', 'min:1'],
        ]);

        $user = $request->user();
        $requestedId = isset($validated['last_read_message_id'])
            ? (int) $validated['last_read_message_id']
            : null;

        if ($requestedId !== null) {
            $belongs = Message::query()
                ->where('id', $requestedId)
                ->where('conversation_id', $conversation->id)
                ->exists();
            if (! $belongs) {
                return response()->json([
                    'message' => 'Invalid message cursor for this conversation.',
                    'errors' => [
                        'last_read_message_id' => ['Message does not belong to this conversation.'],
                    ],
                ], 422);
            }
        }

        $targetId = $requestedId ?? (int) (Message::query()
            ->where('conversation_id', $conversation->id)
            ->whereDoesntHave('deletions', fn ($q) => $q->where('user_id', $user->id))
            ->max('id') ?? 0);

        $nextLastReadId = DB::transaction(function () use ($conversation, $user, $targetId) {
            $membership = FamilyGroupMember::query()
                ->where('family_group_id', $conversation->family_group_id)
                ->where('user_id', $user->id)
                ->lockForUpdate()
                ->first();

            if (! $membership) {
                return 0;
            }

            $current = (int) ($membership->last_read_message_id ?? 0);
            $next = max($current, $targetId);

            if ($next > $current || $membership->last_read_at === null) {
                $membership->update([
                    'last_read_message_id' => $next > 0 ? $next : null,
                    'last_read_at' => now(),
                ]);
            }

            return $next;
        });

        $unreadCount = Message::query()
            ->where('conversation_id', $conversation->id)
            ->where('id', '>', $nextLastReadId)
            ->where('sender_id', '!=', $user->id)
            ->whereNull('unsent_at')
            ->whereDoesntHave('deletions', fn ($q) => $q->where('user_id', $user->id))
            ->count();

        return response()->json([
            'conversation_id' => $conversation->id,
            'last_read_message_id' => $nextLastReadId > 0 ? $nextLastReadId : null,
            'unread_count' => $unreadCount,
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
