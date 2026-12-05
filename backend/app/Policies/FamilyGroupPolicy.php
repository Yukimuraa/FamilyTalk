<?php

namespace App\Policies;

use App\Models\FamilyGroup;
use App\Models\User;

class FamilyGroupPolicy
{
    public function view(User $user, FamilyGroup $familyGroup): bool
    {
        return $familyGroup->hasMember($user);
    }

    public function update(User $user, FamilyGroup $familyGroup): bool
    {
        return $familyGroup->canManageProfile($user);
    }
}
