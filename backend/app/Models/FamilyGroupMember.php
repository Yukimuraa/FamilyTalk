<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'family_group_id',
    'user_id',
    'role',
    'joined_at',
    'last_read_message_id',
    'last_read_at',
])]
class FamilyGroupMember extends Model
{
    public function familyGroup(): BelongsTo
    {
        return $this->belongsTo(FamilyGroup::class);
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    protected function casts(): array
    {
        return [
            'joined_at' => 'datetime',
            'last_read_message_id' => 'integer',
            'last_read_at' => 'datetime',
        ];
    }
}
