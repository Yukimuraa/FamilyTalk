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
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Symfony\Component\HttpFoundation\StreamedResponse;

class FamilyGroupController extends Controller
{
    /**
     * @var array<string, array{ext: string, mime: string}>
     */
    private const ALLOWED_AVATAR_MIMES = [
        'image/jpeg' => ['ext' => 'jpg', 'mime' => 'image/jpeg'],
        'image/jpg' => ['ext' => 'jpg', 'mime' => 'image/jpeg'],
        'image/png' => ['ext' => 'png', 'mime' => 'image/png'],
        'image/webp' => ['ext' => 'webp', 'mime' => 'image/webp'],
    ];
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
                'avatar_url' => $group->avatar_path ? "/family-groups/{$group->id}/avatar" : null,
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
                'avatar_url' => null,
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
                'avatar_url' => $group->avatar_path ? "/family-groups/{$group->id}/avatar" : null,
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

        return response()->json([
            'family_group' => $this->formatDetailedGroup($familyGroup, $request->user()->id),
        ]);
    }

    public function update(Request $request, FamilyGroup $familyGroup): JsonResponse
    {
        Gate::authorize('update', $familyGroup);

        $validated = $request->validate([
            'name' => ['required', 'string', 'min:2', 'max:100'],
        ], [
            'name.required' => 'Please enter a family group name.',
            'name.min' => 'Family group name must be at least 2 characters.',
            'name.max' => 'Family group name cannot exceed 100 characters.',
        ]);

        $name = trim($validated['name']);
        if (mb_strlen($name) < 2) {
            return response()->json([
                'message' => 'Family group name must be at least 2 characters.',
                'errors' => ['name' => ['Family group name must be at least 2 characters.']],
            ], 422);
        }

        DB::transaction(function () use ($familyGroup, $name) {
            $familyGroup->update(['name' => $name]);
            $familyGroup->conversation?->update(['name' => $name]);
        });

        return response()->json([
            'family_group' => $this->formatDetailedGroup($familyGroup->fresh(), $request->user()->id),
        ]);
    }

    public function uploadAvatar(Request $request, FamilyGroup $familyGroup): JsonResponse
    {
        Gate::authorize('update', $familyGroup);

        $request->validate([
            'avatar' => ['required', 'file', 'max:5120'],
        ], [
            'avatar.required' => 'Please select a group photo to upload.',
            'avatar.file' => 'Invalid group photo upload.',
            'avatar.max' => 'Group photo must be 5 MB or smaller.',
        ]);

        $file = $request->file('avatar');
        if ($file === null || ! $file->isValid()) {
            return response()->json([
                'message' => 'Group photo upload failed before reaching the server. Please try again.',
                'errors' => ['avatar' => ['Upload failed.']],
            ], 422);
        }

        $detectedMime = strtolower(trim(explode(';', (string) $file->getMimeType())[0]));
        $resolved = self::ALLOWED_AVATAR_MIMES[$detectedMime] ?? null;

        if ($resolved === null) {
            return response()->json([
                'message' => 'Unsupported image format. Please upload a JPG, PNG, or WebP photo.',
                'errors' => ['avatar' => ['Unsupported image format.']],
            ], 422);
        }

        $directory = "group_avatars/{$familyGroup->id}";
        $filename = Str::uuid()->toString().'.'.$resolved['ext'];
        $storedPath = Storage::disk('local')->putFileAs($directory, $file, $filename);

        if ($storedPath === false) {
            return response()->json([
                'message' => 'Unable to store group photo on the server. Please try again.',
            ], 500);
        }

        $oldPath = $familyGroup->avatar_path;
        $familyGroup->update(['avatar_path' => $storedPath]);

        if ($oldPath && $oldPath !== $storedPath) {
            Storage::disk('local')->delete($oldPath);
        }

        return response()->json([
            'family_group' => $this->formatDetailedGroup($familyGroup->fresh(), $request->user()->id),
        ]);
    }

    public function deleteAvatar(Request $request, FamilyGroup $familyGroup): JsonResponse
    {
        Gate::authorize('update', $familyGroup);

        $oldPath = $familyGroup->avatar_path;
        $familyGroup->update(['avatar_path' => null]);

        if ($oldPath) {
            Storage::disk('local')->delete($oldPath);
        }

        return response()->json([
            'family_group' => $this->formatDetailedGroup($familyGroup->fresh(), $request->user()->id),
        ]);
    }

    public function streamAvatar(Request $request, FamilyGroup $familyGroup): StreamedResponse|JsonResponse
    {
        Gate::authorize('view', $familyGroup);

        $disk = Storage::disk('local');
        if (! $familyGroup->avatar_path || ! $disk->exists($familyGroup->avatar_path)) {
            return response()->json(['message' => 'Group photo not found.'], 404);
        }

        $fullPath = $disk->path($familyGroup->avatar_path);
        $ext = strtolower(pathinfo($familyGroup->avatar_path, PATHINFO_EXTENSION));
        $mimeType = match ($ext) {
            'png' => 'image/png',
            'webp' => 'image/webp',
            default => 'image/jpeg',
        };
        $size = filesize($fullPath);

        return response()->stream(function () use ($fullPath) {
            $stream = fopen($fullPath, 'rb');
            if ($stream !== false) {
                fpassthru($stream);
                fclose($stream);
            }
        }, 200, [
            'Content-Type' => $mimeType,
            'Content-Length' => $size !== false ? (string) $size : '0',
            'Cache-Control' => 'private, no-store',
        ]);
    }

    /**
     * @return array<string, mixed>
     */
    private function formatDetailedGroup(FamilyGroup $familyGroup, int $viewerId): array
    {
        $familyGroup->load([
            'conversation:id,family_group_id,name',
            'members' => fn ($query) => $query->with('user:id,name,preferred_language')->orderBy('joined_at'),
        ]);

        $currentMembership = $familyGroup->members->firstWhere('user_id', $viewerId);

        return [
            'id' => $familyGroup->id,
            'name' => $familyGroup->name,
            'owner_id' => $familyGroup->owner_id,
            'invitation_code' => $familyGroup->invitation_code,
            'avatar_url' => $familyGroup->avatar_path ? "/family-groups/{$familyGroup->id}/avatar" : null,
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
        ];
    }
}
