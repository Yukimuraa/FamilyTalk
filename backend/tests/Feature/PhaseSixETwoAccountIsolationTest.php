<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PhaseSixETwoAccountIsolationTest extends TestCase
{
    use RefreshDatabase;

    /**
     * @return array<string, string>
     */
    private function authHeaders(string $token): array
    {
        $this->app['auth']->forgetGuards();

        return ['Authorization' => "Bearer $token"];
    }

    public function test_two_account_isolation_across_conversations_actions_reactions_reports_and_outsiders(): void
    {
        $alice = User::factory()->create(['name' => 'Alice', 'preferred_language' => 'en']);
        $bob = User::factory()->create(['name' => 'Bob', 'preferred_language' => 'fil']);
        $eve = User::factory()->create(['name' => 'Eve', 'preferred_language' => 'hil']);

        $aliceToken = $alice->createToken('alice')->plainTextToken;
        $bobToken = $bob->createToken('bob')->plainTextToken;
        $eveToken = $eve->createToken('eve')->plainTextToken;

        // Alice creates group; Bob joins; Eve is an outsider
        $group = $this->withHeaders($this->authHeaders($aliceToken))
            ->postJson('/api/family-groups', ['name' => 'Alice & Bob'])
            ->assertCreated();
        $convId = (int) $group->json('family_group.conversation_id');
        $inviteCode = $group->json('family_group.invitation_code');

        $this->withHeaders($this->authHeaders($bobToken))
            ->postJson('/api/family-groups/join', ['invitation_code' => $inviteCode])
            ->assertOk();

        // Eve creates her own separate group
        $eveGroup = $this->withHeaders($this->authHeaders($eveToken))
            ->postJson('/api/family-groups', ['name' => 'Eve Only'])
            ->assertCreated();
        $eveConvId = (int) $eveGroup->json('family_group.conversation_id');

        // Alice sends a message
        $msgRes = $this->withHeaders($this->authHeaders($aliceToken))
            ->postJson("/api/conversations/{$convId}/messages", [
                'body' => 'Private family update',
            ])
            ->assertCreated();
        $msgId = (int) $msgRes->json('message.id');

        // Eve (non-member) is rejected on every endpoint
        $this->withHeaders($this->authHeaders($eveToken))
            ->getJson("/api/conversations/{$convId}/messages")
            ->assertForbidden();
        $this->withHeaders($this->authHeaders($eveToken))
            ->postJson("/api/conversations/{$convId}/messages", ['body' => 'Intrusion'])
            ->assertForbidden();
        $this->withHeaders($this->authHeaders($eveToken))
            ->postJson("/api/messages/{$msgId}/pin")
            ->assertForbidden();
        $this->withHeaders($this->authHeaders($eveToken))
            ->putJson("/api/messages/{$msgId}/reaction", ['emoji' => '👍'])
            ->assertForbidden();
        $this->withHeaders($this->authHeaders($eveToken))
            ->postJson("/api/messages/{$msgId}/report", ['reason' => 'spam'])
            ->assertForbidden();
        $this->withHeaders($this->authHeaders($eveToken))
            ->postJson("/api/messages/{$msgId}/forward", ['destination_conversation_id' => $eveConvId])
            ->assertForbidden();
        $this->withHeaders($this->authHeaders($eveToken))
            ->deleteJson("/api/messages/{$msgId}")
            ->assertForbidden();

        // Bob cannot unsend Alice's message
        $this->withHeaders($this->authHeaders($bobToken))
            ->postJson("/api/messages/{$msgId}/unsend")
            ->assertForbidden();

        // Bob cannot forward Alice's message to Eve's conversation
        $this->withHeaders($this->authHeaders($bobToken))
            ->postJson("/api/messages/{$msgId}/forward", ['destination_conversation_id' => $eveConvId])
            ->assertForbidden();

        // Bob deletes for himself: Bob no longer sees it, Alice still sees it
        $this->withHeaders($this->authHeaders($bobToken))
            ->deleteJson("/api/messages/{$msgId}")
            ->assertOk();

        $bobMessages = $this->withHeaders($this->authHeaders($bobToken))
            ->getJson("/api/conversations/{$convId}/messages")
            ->assertOk();
        $this->assertCount(0, $bobMessages->json('messages'));

        $aliceMessages = $this->withHeaders($this->authHeaders($aliceToken))
            ->getJson("/api/conversations/{$convId}/messages")
            ->assertOk();
        $this->assertCount(1, $aliceMessages->json('messages'));

        // Bob cannot react or reply to a message he deleted for himself
        $this->withHeaders($this->authHeaders($bobToken))
            ->putJson("/api/messages/{$msgId}/reaction", ['emoji' => '❤️'])
            ->assertStatus(422);
        $this->withHeaders($this->authHeaders($bobToken))
            ->postJson("/api/conversations/{$convId}/messages", [
                'body' => 'Reply to deleted-for-me',
                'reply_to_message_id' => $msgId,
            ])
            ->assertStatus(422);
    }
}
