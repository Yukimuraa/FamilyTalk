<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'sender_id',
    'receiver_id',
    'status',
    'active_pair_key',
    'responded_at',
])]
class FriendRequest extends Model
{
    public const STATUS_PENDING = 'pending';
    public const STATUS_ACCEPTED = 'accepted';
    public const STATUS_DECLINED = 'declined';
    public const STATUS_CANCELLED = 'cancelled';
    public const STATUS_REMOVED = 'removed';

    public function sender(): BelongsTo
    {
        return $this->belongsTo(User::class, 'sender_id');
    }

    public function receiver(): BelongsTo
    {
        return $this->belongsTo(User::class, 'receiver_id');
    }

    public static function pairKeyFor(int $userAId, int $userBId): string
    {
        $first = min($userAId, $userBId);
        $second = max($userAId, $userBId);

        return "{$first}:{$second}";
    }

    protected function casts(): array
    {
        return [
            'responded_at' => 'datetime',
        ];
    }
}
