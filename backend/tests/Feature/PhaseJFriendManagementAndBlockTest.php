<?php

namespace Tests\Feature;

use App\Models\Conversation;
use App\Models\FamilyGroup;
use App\Models\FamilyGroupMember;
use App\Models\FriendRequest;
use App\Models\Message;
use App\Models\User;
use App\Models\UserBlock;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PhaseJFriendManagementAndBlockTest extends TestCase
{
    use RefreshDatabase;

    private function makeFriends(User $alice, User $bob): FriendRequest
    {
        return FriendRequest::create([
            'sender_id' => $alice->id,
            'receiver_id' => $bob->id,
            'status' => FriendRequest::STATUS_ACCEPTED,
            'active_pair_key' => FriendRequest::pairKeyFor($alice->id, $bob->id),
            'responded_at' => now(),
        ]);
    }

    public function test_list_and_remove_friend_preserves_messages_and_allows_re_request(): void
    {
        $alice = User::factory()->create(['name' => 'Alice']);
        $bob = User::factory()->create(['name' => 'Bob']);
        $carol = User::factory()->create(['name' => 'Carol']);

        $this->makeFriends($alice, $bob);

        $group = FamilyGroup::create([
            'name' => 'Alice & Bob',
            'owner_id' => $alice->id,
            'invitation_code' => 'AB12-3456',
        ]);
        FamilyGroupMember::create([
            'family_group_id' => $group->id,
            'user_id' => $alice->id,
            'role' => 'owner',
        ]);
        FamilyGroupMember::create([
            'family_group_id' => $group->id,
            'user_id' => $bob->id,
            'role' => 'member',
        ]);
        $conversation = Conversation::create([
            'family_group_id' => $group->id,
            'name' => $group->name,
        ]);
        $msg = Message::create([
            'conversation_id' => $conversation->id,
            'sender_id' => $alice->id,
            'type' => 'text',
            'body' => 'Saved memory',
        ]);

        // Alice and Bob see each other; Carol sees none
        $this->actingAs($alice)->getJson('/api/friends')->assertOk()->assertJsonCount(1, 'friends');
        $this->actingAs($bob)->getJson('/api/friends')->assertOk()->assertJsonCount(1, 'friends');
        $this->actingAs($carol)->getJson('/api/friends')->assertOk()->assertJsonCount(0, 'friends');

        // Bob (recipient) removes friendship
        $this->actingAs($bob)
            ->deleteJson("/api/friends/{$alice->id}")
            ->assertOk();

        $this->actingAs($alice)->getJson('/api/friends')->assertOk()->assertJsonCount(0, 'friends');
        $this->actingAs($bob)->getJson('/api/friends')->assertOk()->assertJsonCount(0, 'friends');

        // Messages and conversation remain intact
        $this->assertDatabaseHas('messages', ['id' => $msg->id, 'body' => 'Saved memory']);
        $this->assertDatabaseHas('conversations', ['id' => $conversation->id]);

        // Can send a new friend request afterward
        $this->actingAs($alice)
            ->postJson('/api/friend-requests', ['receiver_id' => $bob->id])
            ->assertCreated();
    }

    public function test_blocking_rules_direct_messages_shared_groups_and_unblocking(): void
    {
        $alice = User::factory()->create(['name' => 'Alice']);
        $bob = User::factory()->create(['name' => 'Bob']);
        $carol = User::factory()->create(['name' => 'Carol']);

        $this->makeFriends($alice, $bob);

        // Pending request between Bob and Carol
        FriendRequest::create([
            'sender_id' => $bob->id,
            'receiver_id' => $carol->id,
            'status' => FriendRequest::STATUS_PENDING,
            'active_pair_key' => FriendRequest::pairKeyFor($bob->id, $carol->id),
        ]);

        // Direct 2-member conversation between Alice & Bob
        $directGroup = FamilyGroup::create([
            'name' => 'Direct AB',
            'owner_id' => $alice->id,
            'invitation_code' => 'DIR1-2345',
        ]);
        FamilyGroupMember::create(['family_group_id' => $directGroup->id, 'user_id' => $alice->id, 'role' => 'owner']);
        FamilyGroupMember::create(['family_group_id' => $directGroup->id, 'user_id' => $bob->id, 'role' => 'member']);
        $directConv = Conversation::create(['family_group_id' => $directGroup->id, 'name' => 'Direct AB']);
        $oldDirectMsg = Message::create([
            'conversation_id' => $directConv->id,
            'sender_id' => $alice->id,
            'type' => 'text',
            'body' => 'Before block',
        ]);

        // Shared 3-member family group (Alice, Bob, Carol)
        $sharedGroup = FamilyGroup::create([
            'name' => 'Shared Family',
            'owner_id' => $alice->id,
            'invitation_code' => 'SHR1-2345',
        ]);
        FamilyGroupMember::create(['family_group_id' => $sharedGroup->id, 'user_id' => $alice->id, 'role' => 'owner']);
        FamilyGroupMember::create(['family_group_id' => $sharedGroup->id, 'user_id' => $bob->id, 'role' => 'member']);
        FamilyGroupMember::create(['family_group_id' => $sharedGroup->id, 'user_id' => $carol->id, 'role' => 'member']);
        $sharedConv = Conversation::create(['family_group_id' => $sharedGroup->id, 'name' => 'Shared Family']);

        // Cannot block self
        $this->actingAs($alice)
            ->postJson('/api/blocks', ['blocked_user_id' => $alice->id])
            ->assertStatus(422);

        // Alice blocks Bob -> removes friendship
        $this->actingAs($alice)
            ->postJson('/api/blocks', ['blocked_user_id' => $bob->id])
            ->assertCreated();

        // Duplicate block handled safely (200)
        $this->actingAs($alice)
            ->postJson('/api/blocks', ['blocked_user_id' => $bob->id])
            ->assertOk();

        // Friendship removed
        $this->actingAs($alice)->getJson('/api/friends')->assertOk()->assertJsonCount(0, 'friends');

        // Carol blocks Bob -> cancels pending request between Bob and Carol
        $this->actingAs($carol)
            ->postJson('/api/blocks', ['blocked_user_id' => $bob->id])
            ->assertCreated();
        $this->actingAs($bob)->getJson('/api/friend-requests')->assertOk()->assertJsonCount(0, 'sent');

        // Blocked users hidden from search and cannot send friend requests in either direction
        $this->actingAs($alice)->getJson('/api/users/search?q=Bob')->assertOk()->assertJsonCount(0, 'users');
        $this->actingAs($bob)->getJson('/api/users/search?q=Alice')->assertOk()->assertJsonCount(0, 'users');
        $this->actingAs($alice)->postJson('/api/friend-requests', ['receiver_id' => $bob->id])->assertStatus(422);
        $this->actingAs($bob)->postJson('/api/friend-requests', ['receiver_id' => $alice->id])->assertStatus(422);

        // Direct messages blocked in both directions, history preserved
        $this->actingAs($alice)->postJson("/api/conversations/{$directConv->id}/messages", ['body' => 'Blocked?'])->assertForbidden();
        $this->actingAs($bob)->postJson("/api/conversations/{$directConv->id}/messages", ['body' => 'Blocked?'])->assertForbidden();
        $this->assertDatabaseHas('messages', ['id' => $oldDirectMsg->id, 'body' => 'Before block']);

        // Shared 3-member family group messaging remains functional
        $this->actingAs($alice)->postJson("/api/conversations/{$sharedConv->id}/messages", ['body' => 'Group still works'])->assertCreated();
        $this->actingAs($carol)->postJson("/api/conversations/{$sharedConv->id}/messages", ['body' => 'Hi everyone'])->assertCreated();

        // Block list isolation: Bob cannot see Alice's block record, cannot unblock himself
        $this->actingAs($bob)->getJson('/api/blocks')->assertOk()->assertJsonCount(0, 'blocked_users');
        $this->actingAs($bob)->deleteJson("/api/blocks/{$alice->id}")->assertNotFound();
        $this->actingAs($alice)->getJson('/api/blocks')->assertOk()->assertJsonCount(1, 'blocked_users');

        // Alice unblocks Bob -> friendship does NOT return, new request is allowed
        $this->actingAs($alice)->deleteJson("/api/blocks/{$bob->id}")->assertOk();
        $this->assertSame(0, UserBlock::where('blocker_id', $alice->id)->where('blocked_id', $bob->id)->count());
        $this->actingAs($alice)->getJson('/api/friends')->assertOk()->assertJsonCount(0, 'friends');
        $this->actingAs($alice)->postJson('/api/friend-requests', ['receiver_id' => $bob->id])->assertCreated();
    }
}
