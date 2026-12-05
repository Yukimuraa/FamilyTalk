<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

#[Fillable(['name', 'owner_id', 'invitation_code', 'avatar_path'])]
class FamilyGroup extends Model
{
    private const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

    public function owner(): BelongsTo
    {
        return $this->belongsTo(User::class, 'owner_id');
    }

    public function members(): HasMany
    {
        return $this->hasMany(FamilyGroupMember::class);
    }

    public function users(): BelongsToMany
    {
        return $this->belongsToMany(User::class, 'family_group_members')
            ->withPivot(['role', 'joined_at'])
            ->withTimestamps();
    }

    public function conversation(): HasOne
    {
        return $this->hasOne(Conversation::class);
    }

    public function hasMember(User $user): bool
    {
        return $this->members()->where('user_id', $user->id)->exists();
    }

    public function canManageProfile(User $user): bool
    {
        if ((int) $this->owner_id === (int) $user->id) {
            return true;
        }

        return $this->members()
            ->where('user_id', $user->id)
            ->whereIn('role', ['owner', 'admin'])
            ->exists();
    }

    public static function generateUniqueInvitationCode(): string
    {
        $alphabetLength = strlen(self::CODE_ALPHABET);

        do {
            $raw = '';
            for ($i = 0; $i < 8; $i++) {
                $raw .= self::CODE_ALPHABET[random_int(0, $alphabetLength - 1)];
            }
            $code = substr($raw, 0, 4).'-'.substr($raw, 4, 4);
        } while (self::where('invitation_code', $code)->exists());

        return $code;
    }
}
