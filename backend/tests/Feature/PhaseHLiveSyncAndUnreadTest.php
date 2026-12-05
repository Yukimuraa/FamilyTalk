<?php

namespace Tests\Feature;

use App\Models\Conversation;
use App\Models\FamilyGroup;
use App\Models\FamilyGroupMember;
use App\Models\Message;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PhaseHLiveSyncAndUnreadTest extends TestCase
{
    use RefreshDatabase;

    private function createGroupSetup(): array
    {
        $alice = User::factory()->create(['preferred_language' => 'en']);
        $bob = User::factory()->create(['preferred_language' => 'fil']);
        $outsider = User::factory()->create(['preferred_language' => 'en']);

        $group = FamilyGroup::create([
            'name' => 'Live Family',
            'owner_id' => $alice->id,
            'invitation_code' => 'LIV1-2345',
        ]);

        FamilyGroupMember::create([
            'family_group_id' => $group->id,
            'user_id' => $alice->id,
            'role' => 'owner',
            'joined_at' => now(),
        ]);

        FamilyGroupMember::create([
            'family_group_id' => $group->id,
            'user_id' => $bob->id,
            'role' => 'member',
            'joined_at' => now(),
        ]);

        $conversation = Conversation::create([
            'family_group_id' => $group->id,
            'name' => $group->name,
        ]);

        return [$alice, $bob, $outsider, $group, $conversation];
    }

    public function test_incremental_sync_returns_new_and_updated_messages_with_isolation(): void
    {
        [$alice, $bob, $outsider, $group, $conversation] = $this->createGroupSetup();

        $m1 = Message::create([
            'conversation_id' => $conversation->id,
            'sender_id' => $alice->id,
            'type' => 'text',
            'body' => 'First message',
        ]);

        $this->travel(2)->seconds();

        // Initial load provides server_time
        $initial = $this->actingAs($bob)
            ->getJson("/api/conversations/{$conversation->id}/messages")
            ->assertOk();
        $cursorTime = $initial->json('server_time');
        $this->assertNotEmpty($cursorTime);

        // Alice sends two messages between polling cycles
        $m2 = Message::create([
            'conversation_id' => $conversation->id,
            'sender_id' => $alice->id,
            'type' => 'text',
            'body' => 'Second message',
        ]);
        $m3 = Message::create([
            'conversation_id' => $conversation->id,
            'sender_id' => $alice->id,
            'type' => 'text',
            'body' => 'Third message',
        ]);

        // Bob syncs after m1
        $sync = $this->actingAs($bob)
            ->getJson("/api/conversations/{$conversation->id}/messages/sync?after_id={$m1->id}&updated_since=".urlencode($cursorTime))
            ->assertOk()
            ->assertJsonCount(2, 'messages')
            ->assertJsonPath('messages.0.id', $m2->id)
            ->assertJsonPath('messages.1.id', $m3->id)
            ->assertJsonPath('latest_message_id', $m3->id);

        $nextCursor = $sync->json('server_time');

        // Reaction on m1 updates updated_at so sync catches it
        $this->actingAs($alice)
            ->putJson("/api/messages/{$m1->id}/reaction", ['emoji' => '❤️'])
            ->assertOk();

        $reactionSync = $this->actingAs($bob)
            ->getJson("/api/conversations/{$conversation->id}/messages/sync?after_id={$m3->id}&updated_since=".urlencode($nextCursor))
            ->assertOk();

        $ids = collect($reactionSync->json('messages'))->pluck('id')->all();
        $this->assertContains($m1->id, $ids);

        // Delete-for-me is user-specific
        $this->actingAs($bob)->deleteJson("/api/messages/{$m2->id}")->assertOk();

        $bobSync = $this->actingAs($bob)
            ->getJson("/api/conversations/{$conversation->id}/messages/sync?after_id=0")
            ->assertOk();
        $bobIds = collect($bobSync->json('messages'))->pluck('id')->all();
        $this->assertNotContains($m2->id, $bobIds);
        $this->assertContains($m2->id, $bobSync->json('deleted_message_ids'));

        $aliceSync = $this->actingAs($alice)
            ->getJson("/api/conversations/{$conversation->id}/messages/sync?after_id=0")
            ->assertOk();
        $aliceIds = collect($aliceSync->json('messages'))->pluck('id')->all();
        $this->assertContains($m2->id, $aliceIds);

        // Outsider is blocked
        $this->actingAs($outsider)
            ->getJson("/api/conversations/{$conversation->id}/messages/sync?after_id=0")
            ->assertForbidden();
    }

    public function test_sync_and_read_endpoints_validate_cursors_and_unread_counts(): void
    {
        [$alice, $bob, $outsider, $group, $conversation] = $this->createGroupSetup();

        // Invalid cursor params
        $this->actingAs($bob)
            ->getJson("/api/conversations/{$conversation->id}/messages/sync?after_id=-5")
            ->assertStatus(422);

        $this->actingAs($bob)
            ->getJson("/api/conversations/{$conversation->id}/messages/sync?updated_since=not-a-date")
            ->assertStatus(422);

        // Alice sends 2 messages; Alice's own unread count stays 0, Bob's becomes 2
        $m1 = Message::create([
            'conversation_id' => $conversation->id,
            'sender_id' => $alice->id,
            'type' => 'text',
            'body' => 'Hello Bob',
        ]);
        $m2 = Message::create([
            'conversation_id' => $conversation->id,
            'sender_id' => $alice->id,
            'type' => 'text',
            'body' => 'Are you there?',
        ]);

        $this->actingAs($alice)
            ->getJson('/api/conversations')
            ->assertOk()
            ->assertJsonPath('conversations.0.unread_count', 0);

        $this->actingAs($bob)
            ->getJson('/api/conversations')
            ->assertOk()
            ->assertJsonPath('conversations.0.unread_count', 2);

        // Outsider cannot mark as read
        $this->actingAs($outsider)
            ->postJson("/api/conversations/{$conversation->id}/read")
            ->assertForbidden();

        // Bob marks up to m1 as read -> unread count drops to 1
        $this->actingAs($bob)
            ->postJson("/api/conversations/{$conversation->id}/read", [
                'last_read_message_id' => $m1->id,
            ])
            ->assertOk()
            ->assertJsonPath('unread_count', 1);

        // Bob marks up to latest -> unread count becomes 0
        $this->actingAs($bob)
            ->postJson("/api/conversations/{$conversation->id}/read")
            ->assertOk()
            ->assertJsonPath('last_read_message_id', $m2->id)
            ->assertJsonPath('unread_count', 0);
    }
}
