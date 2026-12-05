<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable(['blocker_id', 'blocked_id'])]
class UserBlock extends Model
{
    public function blocker(): BelongsTo
    {
        return $this->belongsTo(User::class, 'blocker_id');
    }

    public function blocked(): BelongsTo
    {
        return $this->belongsTo(User::class, 'blocked_id');
    }

    public static function isBlockedBetween(int $userAId, int $userBId): bool
    {
        return self::query()
            ->where(function ($q) use ($userAId, $userBId) {
                $q->where('blocker_id', $userAId)->where('blocked_id', $userBId);
            })
            ->orWhere(function ($q) use ($userAId, $userBId) {
                $q->where('blocker_id', $userBId)->where('blocked_id', $userAId);
            })
            ->exists();
    }

    /**
     * @return array<int, int>
     */
    public static function blockedOtherIdsFor(int $userId): array
    {
        $blockedByMe = self::query()
            ->where('blocker_id', $userId)
            ->pluck('blocked_id')
            ->all();

        $blockingMe = self::query()
            ->where('blocked_id', $userId)
            ->pluck('blocker_id')
            ->all();

        return array_values(array_unique(array_map('intval', array_merge($blockedByMe, $blockingMe))));
    }
}
