<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\FriendRequest;
use App\Models\User;
use App\Models\UserBlock;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class FriendController extends Controller
{
    public function searchUsers(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'q' => ['required', 'string', 'max:100'],
        ], [
            'q.required' => 'Please enter a name or email to search.',
            'q.max' => 'Search query cannot exceed 100 characters.',
        ]);

        $query = trim($validated['q']);
        if (mb_strlen($query) < 2) {
            return response()->json([
                'message' => 'Please enter at least 2 characters to search.',
                'errors' => [
                    'q' => ['Please enter at least 2 characters to search.'],
                ],
            ], 422);
        }

        $viewer = $request->user();
        $lowerQuery = mb_strtolower($query);
        $escapedLike = str_replace(['\\', '%', '_'], ['\\\\', '\\%', '\\_'], $lowerQuery);
        $isEmailSearch = str_contains($lowerQuery, '@');
        $blockedOtherIds = UserBlock::blockedOtherIdsFor($viewer->id);

        $users = User::query()
            ->select(['id', 'name', 'preferred_language', 'avatar_path'])
            ->where('id', '!=', $viewer->id)
            ->when(
                ! empty($blockedOtherIds),
                fn ($q) => $q->whereNotIn('id', $blockedOtherIds)
            )
            ->where(function ($q) use ($escapedLike, $lowerQuery, $isEmailSearch) {
                $q->whereRaw('LOWER(name) LIKE ? ESCAPE ?', ["%{$escapedLike}%", '\\']);
                if ($isEmailSearch) {
                    $q->orWhereRaw('LOWER(email) = ?', [$lowerQuery]);
                }
            })
            ->orderBy('name')
            ->limit(20)
            ->get();

        $userIds = $users->pluck('id')->all();

        $activeRelationships = empty($userIds)
            ? collect()
            : FriendRequest::query()
                ->whereIn('status', [FriendRequest::STATUS_PENDING, FriendRequest::STATUS_ACCEPTED])
                ->where(function ($q) use ($viewer, $userIds) {
                    $q->where(function ($sub) use ($viewer, $userIds) {
                        $sub->where('sender_id', $viewer->id)
                            ->whereIn('receiver_id', $userIds);
                    })->orWhere(function ($sub) use ($viewer, $userIds) {
                        $sub->where('receiver_id', $viewer->id)
                            ->whereIn('sender_id', $userIds);
                    });
                })
                ->get();

        $relationshipByOtherId = [];
        foreach ($activeRelationships as $rel) {
            $otherId = (int) $rel->sender_id === (int) $viewer->id
                ? (int) $rel->receiver_id
                : (int) $rel->sender_id;
            $relationshipByOtherId[$otherId] = $rel;
        }

        $results = $users->map(function (User $user) use ($viewer, $relationshipByOtherId) {
            /** @var FriendRequest|null $rel */
            $rel = $relationshipByOtherId[(int) $user->id] ?? null;

            $status = 'none';
            $requestId = null;

            if ($rel !== null) {
                $requestId = $rel->id;
                if ($rel->status === FriendRequest::STATUS_ACCEPTED) {
                    $status = 'friends';
                } elseif ((int) $rel->sender_id === (int) $viewer->id) {
                    $status = 'request_sent';
                } else {
                    $status = 'incoming_request';
                }
            }

            return [
                'id' => $user->id,
                'name' => $user->name,
                'preferred_language' => $user->preferred_language,
                'avatar_url' => $user->avatar_path ? "/users/{$user->id}/avatar" : null,
                'relationship_status' => $status,
                'friend_request_id' => $requestId,
            ];
        })->values();

        return response()->json([
            'users' => $results,
        ]);
    }

    public function index(Request $request): JsonResponse
    {
        $viewer = $request->user();

        $incoming = FriendRequest::query()
            ->where('receiver_id', $viewer->id)
            ->where('status', FriendRequest::STATUS_PENDING)
            ->with('sender:id,name,preferred_language,avatar_path')
            ->orderByDesc('id')
            ->get()
            ->map(fn (FriendRequest $fr) => $this->formatFriendRequest($fr))
            ->values();

        $sent = FriendRequest::query()
            ->where('sender_id', $viewer->id)
            ->where('status', FriendRequest::STATUS_PENDING)
            ->with('receiver:id,name,preferred_language,avatar_path')
            ->orderByDesc('id')
            ->get()
            ->map(fn (FriendRequest $fr) => $this->formatFriendRequest($fr))
            ->values();

        $friends = FriendRequest::query()
            ->where('status', FriendRequest::STATUS_ACCEPTED)
            ->where(function ($q) use ($viewer) {
                $q->where('sender_id', $viewer->id)
                    ->orWhere('receiver_id', $viewer->id);
            })
            ->with([
                'sender:id,name,preferred_language,avatar_path',
                'receiver:id,name,preferred_language,avatar_path',
            ])
            ->orderByDesc('responded_at')
            ->get()
            ->map(function (FriendRequest $fr) use ($viewer) {
                $other = (int) $fr->sender_id === (int) $viewer->id
                    ? $fr->receiver
                    : $fr->sender;

                return $this->formatPublicUser($other);
            })
            ->values();

        return response()->json([
            'incoming' => $incoming,
            'sent' => $sent,
            'friends' => $friends,
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'receiver_id' => ['required', 'integer', 'exists:users,id'],
        ], [
            'receiver_id.required' => 'Please select a user to send a friend request.',
            'receiver_id.exists' => 'The selected user could not be found.',
        ]);

        $sender = $request->user();
        $receiverId = (int) $validated['receiver_id'];

        if ($sender->id === $receiverId) {
            return response()->json([
                'message' => 'You cannot send a friend request to yourself.',
                'errors' => [
                    'receiver_id' => ['You cannot send a friend request to yourself.'],
                ],
            ], 422);
        }

        $pairKey = FriendRequest::pairKeyFor($sender->id, $receiverId);

        try {
            $result = DB::transaction(function () use ($sender, $receiverId, $pairKey) {
                if (UserBlock::isBlockedBetween($sender->id, $receiverId)) {
                    return ['error' => 'Unable to send friend request to this user.', 'status' => 422];
                }

                $existing = FriendRequest::query()
                    ->where('active_pair_key', $pairKey)
                    ->lockForUpdate()
                    ->first();

                if ($existing !== null) {
                    if ($existing->status === FriendRequest::STATUS_ACCEPTED) {
                        return ['error' => 'You are already friends with this user.', 'status' => 422];
                    }
                    if ((int) $existing->sender_id === (int) $sender->id) {
                        return ['error' => 'A friend request to this user is already pending.', 'status' => 422];
                    }

                    return [
                        'error' => 'This user has already sent you a friend request. Check Incoming Requests to accept or decline.',
                        'status' => 409,
                    ];
                }

                $created = FriendRequest::create([
                    'sender_id' => $sender->id,
                    'receiver_id' => $receiverId,
                    'status' => FriendRequest::STATUS_PENDING,
                    'active_pair_key' => $pairKey,
                ]);

                $created->load([
                    'sender:id,name,preferred_language,avatar_path',
                    'receiver:id,name,preferred_language,avatar_path',
                ]);

                return ['friend_request' => $created];
            });
        } catch (UniqueConstraintViolationException) {
            return response()->json([
                'message' => 'A friend request or friendship already exists between you and this user.',
            ], 409);
        }

        if (isset($result['error'])) {
            return response()->json([
                'message' => $result['error'],
            ], $result['status']);
        }

        return response()->json([
            'friend_request' => $this->formatFriendRequest($result['friend_request']),
        ], 201);
    }

    public function accept(Request $request, FriendRequest $friendRequest): JsonResponse
    {
        $viewer = $request->user();
        if ((int) $friendRequest->receiver_id !== (int) $viewer->id) {
            return response()->json([
                'message' => 'Only the recipient can accept this friend request.',
            ], 403);
        }

        $result = DB::transaction(function () use ($friendRequest) {
            $locked = FriendRequest::query()
                ->whereKey($friendRequest->id)
                ->lockForUpdate()
                ->firstOrFail();

            if ($locked->status !== FriendRequest::STATUS_PENDING) {
                return ['error' => 'Only pending friend requests can be accepted.'];
            }

            $locked->update([
                'status' => FriendRequest::STATUS_ACCEPTED,
                'responded_at' => now(),
                'active_pair_key' => FriendRequest::pairKeyFor(
                    (int) $locked->sender_id,
                    (int) $locked->receiver_id
                ),
            ]);

            $locked->load([
                'sender:id,name,preferred_language,avatar_path',
                'receiver:id,name,preferred_language,avatar_path',
            ]);

            return ['friend_request' => $locked];
        });

        if (isset($result['error'])) {
            return response()->json(['message' => $result['error']], 422);
        }

        return response()->json([
            'friend_request' => $this->formatFriendRequest($result['friend_request']),
        ]);
    }

    public function decline(Request $request, FriendRequest $friendRequest): JsonResponse
    {
        $viewer = $request->user();
        if ((int) $friendRequest->receiver_id !== (int) $viewer->id) {
            return response()->json([
                'message' => 'Only the recipient can decline this friend request.',
            ], 403);
        }

        $result = DB::transaction(function () use ($friendRequest) {
            $locked = FriendRequest::query()
                ->whereKey($friendRequest->id)
                ->lockForUpdate()
                ->firstOrFail();

            if ($locked->status !== FriendRequest::STATUS_PENDING) {
                return ['error' => 'Only pending friend requests can be declined.'];
            }

            $locked->update([
                'status' => FriendRequest::STATUS_DECLINED,
                'responded_at' => now(),
                'active_pair_key' => null,
            ]);

            $locked->load([
                'sender:id,name,preferred_language,avatar_path',
                'receiver:id,name,preferred_language,avatar_path',
            ]);

            return ['friend_request' => $locked];
        });

        if (isset($result['error'])) {
            return response()->json(['message' => $result['error']], 422);
        }

        return response()->json([
            'friend_request' => $this->formatFriendRequest($result['friend_request']),
        ]);
    }

    public function cancel(Request $request, FriendRequest $friendRequest): JsonResponse
    {
        $viewer = $request->user();
        if ((int) $friendRequest->sender_id !== (int) $viewer->id) {
            return response()->json([
                'message' => 'Only the sender can cancel this friend request.',
            ], 403);
        }

        $result = DB::transaction(function () use ($friendRequest) {
            $locked = FriendRequest::query()
                ->whereKey($friendRequest->id)
                ->lockForUpdate()
                ->firstOrFail();

            if ($locked->status !== FriendRequest::STATUS_PENDING) {
                return ['error' => 'Only pending friend requests can be cancelled.'];
            }

            $locked->update([
                'status' => FriendRequest::STATUS_CANCELLED,
                'responded_at' => now(),
                'active_pair_key' => null,
            ]);

            $locked->load([
                'sender:id,name,preferred_language,avatar_path',
                'receiver:id,name,preferred_language,avatar_path',
            ]);

            return ['friend_request' => $locked];
        });

        if (isset($result['error'])) {
            return response()->json(['message' => $result['error']], 422);
        }

        return response()->json([
            'friend_request' => $this->formatFriendRequest($result['friend_request']),
        ]);
    }

    public function friends(Request $request): JsonResponse
    {
        $viewer = $request->user();

        $friends = FriendRequest::query()
            ->where('status', FriendRequest::STATUS_ACCEPTED)
            ->where(function ($q) use ($viewer) {
                $q->where('sender_id', $viewer->id)
                    ->orWhere('receiver_id', $viewer->id);
            })
            ->with([
                'sender:id,name,preferred_language,avatar_path',
                'receiver:id,name,preferred_language,avatar_path',
            ])
            ->orderByDesc('responded_at')
            ->get()
            ->map(function (FriendRequest $fr) use ($viewer) {
                $other = (int) $fr->sender_id === (int) $viewer->id
                    ? $fr->receiver
                    : $fr->sender;

                return $this->formatPublicUser($other);
            })
            ->values();

        return response()->json([
            'friends' => $friends,
        ]);
    }

    public function removeFriend(Request $request, User $user): JsonResponse
    {
        $viewer = $request->user();
        if ((int) $viewer->id === (int) $user->id) {
            return response()->json([
                'message' => 'Invalid friend removal request.',
            ], 422);
        }

        $pairKey = FriendRequest::pairKeyFor($viewer->id, $user->id);

        $removed = DB::transaction(function () use ($pairKey) {
            $friendship = FriendRequest::query()
                ->where('active_pair_key', $pairKey)
                ->where('status', FriendRequest::STATUS_ACCEPTED)
                ->lockForUpdate()
                ->first();

            if (! $friendship) {
                return false;
            }

            $friendship->update([
                'status' => FriendRequest::STATUS_REMOVED,
                'responded_at' => now(),
                'active_pair_key' => null,
            ]);

            return true;
        });

        if (! $removed) {
            return response()->json([
                'message' => 'Friendship not found.',
            ], 404);
        }

        return response()->json([
            'message' => 'Friend removed.',
        ]);
    }

    public function blockedUsers(Request $request): JsonResponse
    {
        $viewer = $request->user();

        $blockedUsers = UserBlock::query()
            ->where('blocker_id', $viewer->id)
            ->with('blocked:id,name,preferred_language,avatar_path')
            ->orderByDesc('id')
            ->get()
            ->map(function (UserBlock $block) {
                return [
                    ...$this->formatPublicUser($block->blocked),
                    'blocked_at' => $block->created_at?->toIso8601String(),
                ];
            })
            ->values();

        return response()->json([
            'blocked_users' => $blockedUsers,
        ]);
    }

    public function blockUser(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'blocked_user_id' => ['required', 'integer', 'exists:users,id'],
        ], [
            'blocked_user_id.required' => 'Please select a user to block.',
            'blocked_user_id.exists' => 'The selected user could not be found.',
        ]);

        $viewer = $request->user();
        $blockedId = (int) $validated['blocked_user_id'];

        if ($viewer->id === $blockedId) {
            return response()->json([
                'message' => 'You cannot block yourself.',
                'errors' => [
                    'blocked_user_id' => ['You cannot block yourself.'],
                ],
            ], 422);
        }

        $pairKey = FriendRequest::pairKeyFor($viewer->id, $blockedId);

        $wasCreated = DB::transaction(function () use ($viewer, $blockedId, $pairKey) {
            $block = UserBlock::firstOrCreate([
                'blocker_id' => $viewer->id,
                'blocked_id' => $blockedId,
            ]);

            $activeRequest = FriendRequest::query()
                ->where('active_pair_key', $pairKey)
                ->lockForUpdate()
                ->first();

            if ($activeRequest !== null) {
                $nextStatus = $activeRequest->status === FriendRequest::STATUS_ACCEPTED
                    ? FriendRequest::STATUS_REMOVED
                    : FriendRequest::STATUS_CANCELLED;

                $activeRequest->update([
                    'status' => $nextStatus,
                    'responded_at' => now(),
                    'active_pair_key' => null,
                ]);
            }

            return $block->wasRecentlyCreated;
        });

        $blockedUser = User::select(['id', 'name', 'preferred_language', 'avatar_path'])
            ->findOrFail($blockedId);

        return response()->json([
            'message' => 'User blocked.',
            'blocked_user' => $this->formatPublicUser($blockedUser),
        ], $wasCreated ? 201 : 200);
    }

    public function unblockUser(Request $request, User $user): JsonResponse
    {
        $viewer = $request->user();

        $deleted = UserBlock::query()
            ->where('blocker_id', $viewer->id)
            ->where('blocked_id', $user->id)
            ->delete();

        if ($deleted === 0) {
            return response()->json([
                'message' => 'Blocked user record not found.',
            ], 404);
        }

        return response()->json([
            'message' => 'User unblocked.',
        ]);
    }

    /**
     * @return array<string, mixed>
     */
    private function formatFriendRequest(FriendRequest $friendRequest): array
    {
        return [
            'id' => $friendRequest->id,
            'sender_id' => $friendRequest->sender_id,
            'receiver_id' => $friendRequest->receiver_id,
            'status' => $friendRequest->status,
            'responded_at' => $friendRequest->responded_at?->toIso8601String(),
            'created_at' => $friendRequest->created_at?->toIso8601String(),
            'sender' => $friendRequest->relationLoaded('sender') && $friendRequest->sender
                ? $this->formatPublicUser($friendRequest->sender)
                : null,
            'receiver' => $friendRequest->relationLoaded('receiver') && $friendRequest->receiver
                ? $this->formatPublicUser($friendRequest->receiver)
                : null,
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function formatPublicUser(User $user): array
    {
        return [
            'id' => $user->id,
            'name' => $user->name,
            'preferred_language' => $user->preferred_language,
            'avatar_url' => $user->avatar_path ? "/users/{$user->id}/avatar" : null,
        ];
    }
}
