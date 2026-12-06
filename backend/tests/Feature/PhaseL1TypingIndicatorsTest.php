<?php

namespace Tests\Feature;

use App\Models\Conversation;
use App\Models\FamilyGroup;
use App\Models\FamilyGroupMember;
use App\Models\User;
use App\Models\UserBlock;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PhaseL1TypingIndicatorsTest extends TestCase
{
    use RefreshDatabase;

    private function createGroup(): array
    {
        $alice = User::factory()->create(['name' => 'Alice']);
        $bob = User::factory()->create(['name' => 'Bob']);
        $outsider = User::factory()->create(['name' => 'Outsider']);

        $group = FamilyGroup::create([
            'name' => 'Typing Family',
            'owner_id' => $alice->id,
            'invitation_code' => 'TYP1-2345',
        ]);
        FamilyGroupMember::create(['family_group_id' => $group->id, 'user_id' => $alice->id, 'role' => 'owner']);
        FamilyGroupMember::create(['family_group_id' => $group->id, 'user_id' => $bob->id, 'role' => 'member']);

        $conversation = Conversation::create(['family_group_id' => $group->id, 'name' => 'Typing Family']);

        return [$alice, $bob, $outsider, $group, $conversation];
    }

    public function test_typing_auth_isolation_expiration_and_message_clear(): void
    {
        [$alice, $bob, $outsider, $group, $conversation] = $this->createGroup();

        $otherGroup = FamilyGroup::create([
            'name' => 'Other Group',
            'owner_id' => $alice->id,
            'invitation_code' => 'OTH1-2345',
        ]);
        FamilyGroupMember::create(['family_group_id' => $otherGroup->id, 'user_id' => $alice->id, 'role' => 'owner']);
        $otherConv = Conversation::create(['family_group_id' => $otherGroup->id, 'name' => 'Other Group']);

        // Unauthenticated rejected
        $this->postJson("/api/conversations/{$conversation->id}/typing")->assertUnauthorized();
        $this->getJson("/api/conversations/{$conversation->id}/typing")->assertUnauthorized();

        // Outsider rejected
        $this->actingAs($outsider)->postJson("/api/conversations/{$conversation->id}/typing")->assertForbidden();
        $this->actingAs($outsider)->getJson("/api/conversations/{$conversation->id}/typing")->assertForbidden();

        // Alice marks typing
        $this->actingAs($alice)
            ->postJson("/api/conversations/{$conversation->id}/typing", ['is_typing' => true])
            ->assertOk()
            ->assertJsonPath('is_typing', true);

        // Requesting user (Alice) is excluded from her own GET; Bob sees Alice without private fields
        $this->actingAs($alice)
            ->getJson("/api/conversations/{$conversation->id}/typing")
            ->assertOk()
            ->assertJsonCount(0, 'typing_users');

        $bobRes = $this->actingAs($bob)
            ->getJson("/api/conversations/{$conversation->id}/typing")
            ->assertOk()
            ->assertJsonCount(1, 'typing_users')
            ->assertJsonPath('typing_users.0.id', $alice->id)
            ->assertJsonPath('typing_users.0.name', 'Alice');
        $this->assertArrayNotHasKey('email', $bobRes->json('typing_users.0'));

        // Bob also receives Alice's typing_users in /messages/sync
        $this->actingAs($bob)
            ->getJson("/api/conversations/{$conversation->id}/messages/sync?after_id=0")
            ->assertOk()
            ->assertJsonCount(1, 'typing_users')
            ->assertJsonPath('typing_users.0.id', $alice->id)
            ->assertJsonPath('typing_users.0.name', 'Alice');

        // Does not leak into another conversation
        $this->actingAs($alice)
            ->getJson("/api/conversations/{$otherConv->id}/typing")
            ->assertOk()
            ->assertJsonCount(0, 'typing_users');

        // Sending a message clears Alice's typing state immediately
        $this->actingAs($alice)
            ->postJson("/api/conversations/{$conversation->id}/messages", ['body' => 'Sent!'])
            ->assertCreated();

        $this->actingAs($bob)
            ->getJson("/api/conversations/{$conversation->id}/typing")
            ->assertOk()
            ->assertJsonCount(0, 'typing_users');

        // Typing expires after 5 seconds without refresh
        $this->actingAs($alice)
            ->postJson("/api/conversations/{$conversation->id}/typing", ['is_typing' => true])
            ->assertOk();
        $this->travel(6)->seconds();

        $this->actingAs($bob)
            ->getJson("/api/conversations/{$conversation->id}/typing")
            ->assertOk()
            ->assertJsonCount(0, 'typing_users');
    }

    public function test_typing_respects_direct_message_blocking(): void
    {
        [$alice, $bob, $outsider, $group, $conversation] = $this->createGroup();

        UserBlock::create(['blocker_id' => $alice->id, 'blocked_id' => $bob->id]);

        // Blocked direct conversation cannot send typing updates
        $this->actingAs($alice)->postJson("/api/conversations/{$conversation->id}/typing")->assertForbidden();
        $this->actingAs($bob)->postJson("/api/conversations/{$conversation->id}/typing")->assertForbidden();

        // GET excludes blocked users
        $this->actingAs($bob)
            ->getJson("/api/conversations/{$conversation->id}/typing")
            ->assertOk()
            ->assertJsonCount(0, 'typing_users');
    }
}
