<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Conversation;
use App\Models\FamilyGroup;
use App\Models\FamilyGroupMember;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Gate;

class FamilyGroupController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();

        $groups = $user->familyGroups()
            ->withCount('members')
            ->with('conversation:id,family_group_id,name')
            ->orderBy('family_groups.name')
            ->get()
            ->map(fn (FamilyGroup $group) => [
                'id' => $group->id,
                'name' => $group->name,
                'owner_id' => $group->owner_id,
                'invitation_code' => $group->invitation_code,
                'role' => $group->pivot->role,
                'members_count' => $group->members_count,
                'conversation_id' => $group->conversation?->id,
                'created_at' => $group->created_at?->toIso8601String(),
            ]);

        return response()->json([
            'family_groups' => $groups,
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'name' => ['required', 'string', 'min:2', 'max:100'],
        ]);

        $name = trim($validated['name']);
        if ($name === '') {
            return response()->json([
                'message' => 'Please enter a valid family group name.',
                'errors' => ['name' => ['Please enter a valid family group name.']],
            ], 422);
        }

        $user = $request->user();

        [$group, $conversation] = DB::transaction(function () use ($user, $name) {
            $group = FamilyGroup::create([
                'name' => $name,
                'owner_id' => $user->id,
                'invitation_code' => FamilyGroup::generateUniqueInvitationCode(),
            ]);

            FamilyGroupMember::create([
                'family_group_id' => $group->id,
                'user_id' => $user->id,
                'role' => 'owner',
                'joined_at' => now(),
            ]);

            $conversation = Conversation::create([
                'family_group_id' => $group->id,
                'name' => $group->name,
            ]);

            return [$group, $conversation];
        });

        return response()->json([
            'family_group' => [
                'id' => $group->id,
                'name' => $group->name,
                'owner_id' => $group->owner_id,
                'invitation_code' => $group->invitation_code,
                'role' => 'owner',
                'members_count' => 1,
                'conversation_id' => $conversation->id,
                'created_at' => $group->created_at?->toIso8601String(),
            ],
        ], 201);
    }

    public function join(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'invitation_code' => ['required', 'string', 'min:4', 'max:24'],
        ]);

        $normalizedCode = strtoupper(trim($validated['invitation_code']));

        $group = FamilyGroup::with(['conversation:id,family_group_id,name'])
            ->withCount('members')
            ->where('invitation_code', $normalizedCode)
            ->first();

        if (! $group) {
            return response()->json([
                'message' => 'Invalid invitation code. Please check the code and try again.',
                'errors' => [
                    'invitation_code' => ['Invalid invitation code. Please check the code and try again.'],
                ],
            ], 422);
        }

        $user = $request->user();

        if ($group->hasMember($user)) {
            return response()->json([
                'message' => 'You are already a member of this family group.',
            ], 409);
        }

        FamilyGroupMember::create([
            'family_group_id' => $group->id,
            'user_id' => $user->id,
            'role' => 'member',
            'joined_at' => now(),
        ]);

        $conversation = $group->conversation ?? Conversation::create([
            'family_group_id' => $group->id,
            'name' => $group->name,
        ]);

        return response()->json([
            'message' => 'Joined family group successfully.',
            'family_group' => [
                'id' => $group->id,
                'name' => $group->name,
                'owner_id' => $group->owner_id,
                'invitation_code' => $group->invitation_code,
                'role' => 'member',
                'members_count' => $group->members_count + 1,
                'conversation_id' => $conversation->id,
                'created_at' => $group->created_at?->toIso8601String(),
            ],
        ]);
    }

    public function show(Request $request, FamilyGroup $familyGroup): JsonResponse
    {
        Gate::authorize('view', $familyGroup);

        $familyGroup->load([
            'conversation:id,family_group_id,name',
            'members' => fn ($query) => $query->with('user:id,name,preferred_language')->orderBy('joined_at'),
        ]);

        $currentMembership = $familyGroup->members->firstWhere('user_id', $request->user()->id);

        return response()->json([
            'family_group' => [
                'id' => $familyGroup->id,
                'name' => $familyGroup->name,
                'owner_id' => $familyGroup->owner_id,
                'invitation_code' => $familyGroup->invitation_code,
                'role' => $currentMembership?->role ?? 'member',
                'members_count' => $familyGroup->members->count(),
                'conversation_id' => $familyGroup->conversation?->id,
                'created_at' => $familyGroup->created_at?->toIso8601String(),
                'members' => $familyGroup->members->map(fn (FamilyGroupMember $member) => [
                    'id' => $member->user->id,
                    'name' => $member->user->name,
                    'preferred_language' => $member->user->preferred_language,
                    'role' => $member->role,
                    'joined_at' => $member->joined_at?->toIso8601String(),
                ])->values(),
            ],
        ]);
    }
}
