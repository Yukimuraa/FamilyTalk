<?php

namespace App\Models;

// use Illuminate\Contracts\Auth\MustVerifyEmail;
use Illuminate\Contracts\Auth\MustVerifyEmail;
use App\Notifications\ResetPasswordNotification;
use App\Notifications\VerifyEmailNotification;
use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;

#[Fillable([
    'name',
    'email',
    'password',
    'preferred_language',
    'avatar_path',
    'pending_email',
    'pending_email_token_hash',
    'pending_email_expires_at',
    'last_active_at',
    'show_active_status',
])]
#[Hidden([
    'password',
    'remember_token',
    'pending_email_token_hash',
    'pending_email_expires_at',
])]
class User extends Authenticatable implements MustVerifyEmail
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, Notifiable;

    public function ownedFamilyGroups(): HasMany
    {
        return $this->hasMany(FamilyGroup::class, 'owner_id');
    }

    public function familyGroupMemberships(): HasMany
    {
        return $this->hasMany(FamilyGroupMember::class);
    }

    public function familyGroups(): BelongsToMany
    {
        return $this->belongsToMany(FamilyGroup::class, 'family_group_members')
            ->withPivot(['role', 'joined_at'])
            ->withTimestamps();
    }

    public function messages(): HasMany
    {
        return $this->hasMany(Message::class, 'sender_id');
    }

    public function sendPasswordResetNotification($token): void
    {
        $this->notify(new ResetPasswordNotification($token));
    }

    public function sendEmailVerificationNotification(): void
    {
        $this->notify(new VerifyEmailNotification);
    }

    public function isCurrentlyActive(int $timeoutSeconds = 90): bool
    {
        if (! (bool) ($this->show_active_status ?? true)) {
            return false;
        }

        if ($this->last_active_at === null) {
            return false;
        }

        return $this->last_active_at->greaterThanOrEqualTo(
            now()->subSeconds($timeoutSeconds)
        );
    }

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'pending_email_expires_at' => 'datetime',
            'last_active_at' => 'datetime',
            'show_active_status' => 'boolean',
            'password' => 'hashed',
        ];
    }
}
