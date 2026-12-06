<?php

namespace Tests\Feature;

use App\Models\FriendRequest;
use App\Models\User;
use App\Models\UserBlock;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class PhaseKPresenceTest extends TestCase
{
    use RefreshDatabase;

    private function makeFriends(User $a, User $b): void
    {
        FriendRequest::create([
            'sender_id' => $a->id,
            'receiver_id' => $b->id,
            'status' => FriendRequest::STATUS_ACCEPTED,
            'active_pair_key' => FriendRequest::pairKeyFor($a->id, $b->id),
            'responded_at' => now(),
        ]);
    }

    public function test_heartbeat_requires_auth_uses_server_time_and_times_out_after_90_seconds(): void
    {
        $alice = User::factory()->create(['name' => 'Alice']);
        $bob = User::factory()->create(['name' => 'Bob']);
        $this->makeFriends($alice, $bob);

        $this->postJson('/api/presence/heartbeat')->assertUnauthorized();

        // Client-supplied timestamp is ignored in favor of server time
        $this->actingAs($alice)
            ->postJson('/api/presence/heartbeat', [
                'last_active_at' => '2000-01-01T00:00:00Z',
            ])
            ->assertOk()
            ->assertJsonPath('status', 'active');

        $this->assertTrue($alice->fresh()->isCurrentlyActive());

        // Bob sees Alice as active without raw last_active_at exposed
        $res = $this->actingAs($bob)
            ->getJson('/api/presence/friends')
            ->assertOk()
            ->assertJsonCount(1, 'presence')
            ->assertJsonPath('presence.0.user_id', $alice->id)
            ->assertJsonPath('presence.0.status', 'active');
        $this->assertArrayNotHasKey('last_active_at', $res->json('presence.0'));

        // After 95 seconds without heartbeat, Alice becomes offline
        $this->travel(95)->seconds();
        $this->actingAs($bob)
            ->getJson('/api/presence/friends')
            ->assertOk()
            ->assertJsonPath('presence.0.status', 'offline');
    }

    public function test_presence_respects_privacy_toggle_blocking_and_friendship_isolation(): void
    {
        $alice = User::factory()->create(['name' => 'Alice']);
        $bob = User::factory()->create(['name' => 'Bob']);
        $stranger = User::factory()->create(['name' => 'Stranger']);
        $blockedFriend = User::factory()->create(['name' => 'Blocked']);

        $this->makeFriends($alice, $bob);
        $this->makeFriends($alice, $blockedFriend);
        UserBlock::create(['blocker_id' => $alice->id, 'blocked_id' => $blockedFriend->id]);

        $this->actingAs($alice)->postJson('/api/presence/heartbeat')->assertOk();
        $this->actingAs($bob)->postJson('/api/presence/heartbeat')->assertOk();
        $this->actingAs($blockedFriend)->postJson('/api/presence/heartbeat')->assertOk();
        $this->actingAs($stranger)->postJson('/api/presence/heartbeat')->assertOk();

        // Stranger sees 0 presence entries; Alice sees only Bob (blockedFriend excluded)
        $this->actingAs($stranger)
            ->getJson('/api/presence/friends')
            ->assertOk()
            ->assertJsonCount(0, 'presence');

        $this->actingAs($alice)
            ->getJson('/api/presence/friends')
            ->assertOk()
            ->assertJsonCount(1, 'presence')
            ->assertJsonPath('presence.0.user_id', $bob->id);

        $this->actingAs($blockedFriend)
            ->getJson('/api/presence/friends')
            ->assertOk()
            ->assertJsonCount(0, 'presence');

        // Disabling active status hides Alice immediately
        $this->actingAs($alice)
            ->patchJson('/api/user/presence-preference', ['show_active_status' => false])
            ->assertOk()
            ->assertJsonPath('show_active_status', false);

        $this->actingAs($bob)
            ->getJson('/api/presence/friends')
            ->assertOk()
            ->assertJsonPath('presence.0.status', 'offline');

        // Re-enabling keeps offline until a valid foreground heartbeat arrives
        $this->actingAs($alice)
            ->patchJson('/api/user/presence-preference', ['show_active_status' => true])
            ->assertOk()
            ->assertJsonPath('show_active_status', true);

        $this->actingAs($bob)
            ->getJson('/api/presence/friends')
            ->assertOk()
            ->assertJsonPath('presence.0.status', 'offline');

        $this->actingAs($alice)->postJson('/api/presence/heartbeat')->assertOk();
        $this->actingAs($bob)
            ->getJson('/api/presence/friends')
            ->assertOk()
            ->assertJsonPath('presence.0.status', 'active');
    }

    public function test_bulk_presence_uses_constant_queries_and_heartbeat_is_rate_limited(): void
    {
        $alice = User::factory()->create();
        for ($i = 0; $i < 8; $i++) {
            $friend = User::factory()->create(['last_active_at' => now()]);
            $this->makeFriends($alice, $friend);
        }

        DB::enableQueryLog();
        $this->actingAs($alice)
            ->getJson('/api/presence/friends')
            ->assertOk()
            ->assertJsonCount(8, 'presence');
        $queries = DB::getQueryLog();
        DB::disableQueryLog();

        $this->assertLessThanOrEqual(5, count($queries));

        // Heartbeat rate limit (10/min) triggers 429 on 11th request
        for ($i = 0; $i < 10; $i++) {
            $this->actingAs($alice)->postJson('/api/presence/heartbeat')->assertOk();
        }
        $this->actingAs($alice)->postJson('/api/presence/heartbeat')->assertStatus(429);
    }
}
