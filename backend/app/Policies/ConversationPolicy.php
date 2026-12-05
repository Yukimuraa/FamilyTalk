<?php

namespace App\Policies;

use App\Models\Conversation;
use App\Models\User;
use App\Models\UserBlock;
use Illuminate\Auth\Access\Response;

class ConversationPolicy
{
    public function view(User $user, Conversation $conversation): bool
    {
        return $conversation->familyGroup->hasMember($user);
    }

    public function sendMessage(User $user, Conversation $conversation): Response|bool
    {
        if (! $conversation->familyGroup->hasMember($user)) {
            return false;
        }

        $memberIds = $conversation->familyGroup->members()->pluck('user_id');
        if ($memberIds->count() === 2) {
            $otherId = (int) $memberIds->first(fn ($id) => (int) $id !== (int) $user->id);
            if ($otherId > 0 && UserBlock::isBlockedBetween($user->id, $otherId)) {
                return Response::deny('Messaging is unavailable because one of the accounts has blocked the other.');
            }
        }

        return true;
    }
}
