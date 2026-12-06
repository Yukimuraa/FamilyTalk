<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\FriendRequest;
use App\Models\User;
use App\Models\UserBlock;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PresenceController extends Controller
{
    public const ACTIVE_TIMEOUT_SECONDS = 90;
    private const HEARTBEAT_WRITE_THROTTLE_SECONDS = 15;

    public function heartbeat(Request $request): JsonResponse
    {
        $user = $request->user();
        $now = now();

        if (
            $user->last_active_at === null
            || $user->last_active_at->lessThanOrEqualTo($now->copy()->subSeconds(self::HEARTBEAT_WRITE_THROTTLE_SECONDS))
        ) {
            $user->forceFill(['last_active_at' => $now])->save();
        }

        return response()->json([
            'status' => $user->isCurrentlyActive(self::ACTIVE_TIMEOUT_SECONDS) ? 'active' : 'offline',
            'show_active_status' => (bool) ($user->show_active_status ?? true),
        ]);
    }

    public function offline(Request $request): JsonResponse
    {
        $user = $request->user();
        if ($user->last_active_at !== null) {
            $user->forceFill(['last_active_at' => null])->save();
        }

        return response()->json([
            'status' => 'offline',
        ]);
    }

    public function friendsPresence(Request $request): JsonResponse
    {
        $viewer = $request->user();

        $friendIds = FriendRequest::query()
            ->where('status', FriendRequest::STATUS_ACCEPTED)
            ->where(function ($q) use ($viewer) {
                $q->where('sender_id', $viewer->id)
                    ->orWhere('receiver_id', $viewer->id);
            })
            ->get(['sender_id', 'receiver_id'])
            ->map(fn (FriendRequest $fr) => (int) $fr->sender_id === (int) $viewer->id
                ? (int) $fr->receiver_id
                : (int) $fr->sender_id)
            ->unique()
            ->values()
            ->all();

        if (empty($friendIds)) {
            return response()->json(['presence' => []]);
        }

        $blockedIds = UserBlock::blockedOtherIdsFor($viewer->id);
        $allowedIds = array_values(array_diff($friendIds, $blockedIds));

        if (empty($allowedIds)) {
            return response()->json(['presence' => []]);
        }

        $friends = User::query()
            ->select(['id', 'last_active_at', 'show_active_status'])
            ->whereIn('id', $allowedIds)
            ->get();

        $presence = $friends->map(fn (User $friend) => [
            'user_id' => $friend->id,
            'status' => $friend->isCurrentlyActive(self::ACTIVE_TIMEOUT_SECONDS) ? 'active' : 'offline',
        ])->values();

        return response()->json([
            'presence' => $presence,
        ]);
    }

    public function updatePreference(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'show_active_status' => ['required', 'boolean'],
        ]);

        $user = $request->user();
        $enabled = (bool) $validated['show_active_status'];

        $user->forceFill([
            'show_active_status' => $enabled,
            // Turning OFF clears last_active_at so re-enabling requires a valid foreground heartbeat.
            'last_active_at' => $enabled ? $user->last_active_at : null,
        ])->save();

        return response()->json([
            'show_active_status' => (bool) $user->show_active_status,
            'status' => $user->isCurrentlyActive(self::ACTIVE_TIMEOUT_SECONDS) ? 'active' : 'offline',
        ]);
    }
}
