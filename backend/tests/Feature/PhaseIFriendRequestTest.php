<?php

namespace Tests\Feature;

use App\Models\Conversation;
use App\Models\FriendRequest;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PhaseIFriendRequestTest extends TestCase
{
    use RefreshDatabase;

    public function test_user_search_requires_auth_excludes_self_and_hides_private_fields(): void
    {
        $alice = User::factory()->create([
            'name' => 'Alice Santos',
            'email' => 'alice.secret@example.com',
            'preferred_language' => 'en',
        ]);
        $bob = User::factory()->create([
            'name' => 'Bob Santos',
            'email' => 'bob.private@example.com',
            'preferred_language' => 'fil',
        ]);

        // Unauthenticated blocked
        $this->getJson('/api/users/search?q=Santos')->assertUnauthorized();
        $this->postJson('/api/friend-requests', ['receiver_id' => $bob->id])->assertUnauthorized();

        // Name search excludes self and hides email/password/token fields
        $res = $this->actingAs($alice)
            ->getJson('/api/users/search?q=Santos')
            ->assertOk()
            ->assertJsonCount(1, 'users')
            ->assertJsonPath('users.0.id', $bob->id)
            ->assertJsonPath('users.0.name', 'Bob Santos')
            ->assertJsonPath('users.0.relationship_status', 'none');

        $userPayload = $res->json('users.0');
        $this->assertArrayNotHasKey('email', $userPayload);
        $this->assertArrayNotHasKey('password', $userPayload);
        $this->assertArrayNotHasKey('remember_token', $userPayload);

        // Partial email does NOT match; exact email matches
        $this->actingAs($alice)
            ->getJson('/api/users/search?q=bob.pri')
            ->assertOk()
            ->assertJsonCount(0, 'users');

        $this->actingAs($alice)
            ->getJson('/api/users/search?q=BOB.PRIVATE@example.com')
            ->assertOk()
            ->assertJsonCount(1, 'users')
            ->assertJsonPath('users.0.id', $bob->id);
    }

    public function test_friend_request_lifecycle_rules_and_authorization(): void
    {
        $alice = User::factory()->create(['name' => 'Alice']);
        $bob = User::factory()->create(['name' => 'Bob']);
        $carol = User::factory()->create(['name' => 'Carol']);

        // Self-request rejected
        $this->actingAs($alice)
            ->postJson('/api/friend-requests', ['receiver_id' => $alice->id])
            ->assertStatus(422);

        // Alice sends request to Bob
        $create = $this->actingAs($alice)
            ->postJson('/api/friend-requests', ['receiver_id' => $bob->id])
            ->assertCreated()
            ->assertJsonPath('friend_request.status', 'pending');

        $requestId = $create->json('friend_request.id');

        // Duplicate pending request rejected
        $this->actingAs($alice)
            ->postJson('/api/friend-requests', ['receiver_id' => $bob->id])
            ->assertStatus(422);

        // Opposite-direction pending request handled safely (409)
        $this->actingAs($bob)
            ->postJson('/api/friend-requests', ['receiver_id' => $alice->id])
            ->assertStatus(409);

        // Carol sees neither Alice's sent nor Bob's incoming request
        $this->actingAs($carol)
            ->getJson('/api/friend-requests')
            ->assertOk()
            ->assertJsonCount(0, 'incoming')
            ->assertJsonCount(0, 'sent');

        // Only receiver (Bob) can accept or decline; sender (Alice) and Carol cannot
        $this->actingAs($alice)
            ->postJson("/api/friend-requests/{$requestId}/accept")
            ->assertForbidden();
        $this->actingAs($carol)
            ->postJson("/api/friend-requests/{$requestId}/decline")
            ->assertForbidden();

        // Only sender (Alice) can cancel
        $this->actingAs($bob)
            ->postJson("/api/friend-requests/{$requestId}/cancel")
            ->assertForbidden();

        // Bob accepts; no conversation is auto-created
        $conversationsBefore = Conversation::count();
        $this->actingAs($bob)
            ->postJson("/api/friend-requests/{$requestId}/accept")
            ->assertOk()
            ->assertJsonPath('friend_request.status', 'accepted');
        $this->assertSame($conversationsBefore, Conversation::count());

        // Non-pending request cannot be cancelled or declined again
        $this->actingAs($alice)
            ->postJson("/api/friend-requests/{$requestId}/cancel")
            ->assertStatus(422);
        $this->actingAs($bob)
            ->postJson("/api/friend-requests/{$requestId}/decline")
            ->assertStatus(422);

        // Accepted friendship prevents sending another request
        $this->actingAs($alice)
            ->postJson('/api/friend-requests', ['receiver_id' => $bob->id])
            ->assertStatus(422);
    }

    public function test_decline_and_cancel_lifecycle_allow_future_request(): void
    {
        $alice = User::factory()->create(['name' => 'Alice']);
        $bob = User::factory()->create(['name' => 'Bob']);

        $first = $this->actingAs($alice)
            ->postJson('/api/friend-requests', ['receiver_id' => $bob->id])
            ->assertCreated();
        $firstId = $first->json('friend_request.id');

        $this->actingAs($alice)
            ->postJson("/api/friend-requests/{$firstId}/cancel")
            ->assertOk()
            ->assertJsonPath('friend_request.status', 'cancelled');

        $second = $this->actingAs($alice)
            ->postJson('/api/friend-requests', ['receiver_id' => $bob->id])
            ->assertCreated();
        $secondId = $second->json('friend_request.id');

        $this->actingAs($bob)
            ->postJson("/api/friend-requests/{$secondId}/decline")
            ->assertOk()
            ->assertJsonPath('friend_request.status', 'declined');

        $this->assertSame(
            'declined',
            FriendRequest::findOrFail($secondId)->status
        );
    }
}
