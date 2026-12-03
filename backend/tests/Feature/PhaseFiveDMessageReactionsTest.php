<?php

namespace Tests\Feature;

use App\Models\Message;
use App\Models\MessageReaction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PhaseFiveDMessageReactionsTest extends TestCase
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

    /**
     * @return array{
     *     memberA: User,
     *     tokenA: string,
     *     memberB: User,
     *     tokenB: string,
     *     outsiderToken: string,
     *     conversationId: int
     * }
     */
    private function seedConversation(): array
    {
        $memberA = User::factory()->create(['name' => 'Lola Rosa']);
        $memberB = User::factory()->create(['name' => 'Marco']);
        $outsider = User::factory()->create(['name' => 'Outsider']);

        $tokenA = $memberA->createToken('a')->plainTextToken;
        $tokenB = $memberB->createToken('b')->plainTextToken;
        $outsiderToken = $outsider->createToken('o')->plainTextToken;

        $group = $this->withHeaders($this->authHeaders($tokenA))
            ->postJson('/api/family-groups', ['name' => 'Damasing Family'])
            ->assertCreated();
        $code = $group->json('family_group.invitation_code');
        $conversationId = (int) $group->json('family_group.conversation_id');

        $this->withHeaders($this->authHeaders($tokenB))
            ->postJson('/api/family-groups/join', ['invitation_code' => $code])
            ->assertOk();

        return compact(
            'memberA',
            'tokenA',
            'memberB',
            'tokenB',
            'outsiderToken',
            'conversationId',
        );
    }

    public function test_create_replace_remove_and_multi_user_reactions_on_text_and_voice(): void
    {
        $fx = $this->seedConversation();

        $textRes = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/conversations/{$fx['conversationId']}/messages", [
                'body' => 'Kaon na ta!',
            ])
            ->assertCreated();
        $textId = (int) $textRes->json('message.id');

        $voice = Message::create([
            'conversation_id' => $fx['conversationId'],
            'sender_id' => $fx['memberA']->id,
            'type' => 'voice',
            'transcript' => 'Maayong gab-i',
            'audio_path' => "voice_messages/{$fx['conversationId']}/clip.webm",
            'audio_mime_type' => 'audio/webm',
            'audio_duration_ms' => 1500,
            'audio_size_bytes' => 100,
            'processing_status' => 'completed',
        ]);

        // Add multi-codepoint ZWJ/flag/skin-tone reactions on voice & text
        $r1 = $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->putJson("/api/messages/{$textId}/reaction", ['emoji' => '❤️'])
            ->assertOk();
        $r1->assertJsonPath('message.my_reaction', '❤️');
        $r1->assertJsonPath('message.reactions.0.emoji', '❤️');
        $r1->assertJsonPath('message.reactions.0.count', 1);
        $r1->assertJsonPath('message.reactions.0.reacted_by_me', true);

        // Second user reacts with same emoji -> count becomes 2
        $r2 = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->putJson("/api/messages/{$textId}/reaction", ['emoji' => '❤️'])
            ->assertOk();
        $r2->assertJsonPath('message.reactions.0.count', 2);
        $r2->assertJsonPath('message.reactions.0.reacted_by_me', true);

        // Member A switches to a multi-codepoint ZWJ family emoji
        $r3 = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->putJson("/api/messages/{$textId}/reaction", ['emoji' => '👨‍👩‍👧‍👦'])
            ->assertOk();
        $r3->assertJsonPath('message.my_reaction', '👨‍👩‍👧‍👦');
        $this->assertDatabaseCount('message_reactions', 2);

        // Member B toggles off ❤️ by sending ❤️ again
        $r4 = $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->putJson("/api/messages/{$textId}/reaction", ['emoji' => '❤️'])
            ->assertOk();
        $r4->assertJsonPath('message.my_reaction', null);
        $r4->assertJsonCount(1, 'message.reactions');
        $r4->assertJsonPath('message.reactions.0.emoji', '👨‍👩‍👧‍👦');
        $r4->assertJsonPath('message.reactions.0.reacted_by_me', false);

        // Voice message supports flag + skin-tone emojis and persists on refresh
        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->putJson("/api/messages/{$voice->id}/reaction", ['emoji' => '🇵🇭'])
            ->assertOk();
        $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->putJson("/api/messages/{$voice->id}/reaction", ['emoji' => '👍🏽'])
            ->assertOk();

        $index = $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->getJson("/api/conversations/{$fx['conversationId']}/messages")
            ->assertOk();

        $voicePayload = collect($index->json('messages'))->firstWhere('id', $voice->id);
        $this->assertNotNull($voicePayload);
        $this->assertSame('🇵🇭', $voicePayload['my_reaction']);
        $this->assertCount(2, $voicePayload['reactions']);

        // Sequential rapid updates keep unique (message_id, user_id) invariant
        foreach (['😂', '😮', '😢', '🙏'] as $emoji) {
            $this->withHeaders($this->authHeaders($fx['tokenB']))
                ->putJson("/api/messages/{$voice->id}/reaction", ['emoji' => $emoji])
                ->assertOk();
        }
        $this->assertSame(
            1,
            MessageReaction::where('message_id', $voice->id)
                ->where('user_id', $fx['memberB']->id)
                ->count()
        );
    }

    public function test_reactions_reject_non_members_deleted_and_unsent_messages_and_clear_on_unsend(): void
    {
        $fx = $this->seedConversation();

        $msg = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/conversations/{$fx['conversationId']}/messages", [
                'body' => 'Hello family',
            ])
            ->assertCreated();
        $msgId = (int) $msg->json('message.id');

        // Non-member rejected
        $this->withHeaders($this->authHeaders($fx['outsiderToken']))
            ->putJson("/api/messages/{$msgId}/reaction", ['emoji' => '👍'])
            ->assertForbidden();

        // Invalid emoji rejected
        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->putJson("/api/messages/{$msgId}/reaction", ['emoji' => '   '])
            ->assertStatus(422);

        // Add reaction, then memberB deletes message for themselves -> further reaction rejected
        $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->putJson("/api/messages/{$msgId}/reaction", ['emoji' => '👍'])
            ->assertOk();

        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->deleteJson("/api/messages/{$msgId}")
            ->assertOk();

        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->putJson("/api/messages/{$msgId}/reaction", ['emoji' => '😂'])
            ->assertStatus(422);

        // Unsend clears reactions and blocks new reactions
        $unsent = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/messages/{$msgId}/unsend")
            ->assertOk();
        $unsent->assertJsonPath('message.my_reaction', null);
        $unsent->assertJsonCount(0, 'message.reactions');
        $this->assertDatabaseCount('message_reactions', 0);

        $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->putJson("/api/messages/{$msgId}/reaction", ['emoji' => '🙏'])
            ->assertStatus(422);
    }
}
