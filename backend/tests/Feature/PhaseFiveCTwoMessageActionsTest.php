<?php

namespace Tests\Feature;

use App\Jobs\ProcessVoiceMessageJob;
use App\Models\Conversation;
use App\Models\Message;
use App\Models\MessageReminder;
use App\Models\MessageReport;
use App\Models\MessageTranslation;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Bus;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class PhaseFiveCTwoMessageActionsTest extends TestCase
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
     *     outsider: User,
     *     outsiderToken: string,
     *     conversationId: int,
     *     secondConversationId: int,
     *     outsiderConversationId: int
     * }
     */
    private function seedConversations(): array
    {
        $memberA = User::factory()->create([
            'name' => 'Lola Rosa',
            'preferred_language' => 'hil',
        ]);
        $memberB = User::factory()->create([
            'name' => 'Marco',
            'preferred_language' => 'en',
        ]);
        $outsider = User::factory()->create([
            'name' => 'Outsider',
            'preferred_language' => 'en',
        ]);

        $tokenA = $memberA->createToken('test-a')->plainTextToken;
        $tokenB = $memberB->createToken('test-b')->plainTextToken;
        $outsiderToken = $outsider->createToken('test-o')->plainTextToken;

        $group1 = $this->withHeaders($this->authHeaders($tokenA))
            ->postJson('/api/family-groups', ['name' => 'Damasing Family'])
            ->assertCreated();
        $inviteCode = $group1->json('family_group.invitation_code');
        $conversationId = (int) $group1->json('family_group.conversation_id');

        $this->withHeaders($this->authHeaders($tokenB))
            ->postJson('/api/family-groups/join', ['invitation_code' => $inviteCode])
            ->assertOk();

        $group2 = $this->withHeaders($this->authHeaders($tokenA))
            ->postJson('/api/family-groups', ['name' => 'Weekend Plans'])
            ->assertCreated();
        $secondConversationId = (int) $group2->json('family_group.conversation_id');

        $group3 = $this->withHeaders($this->authHeaders($outsiderToken))
            ->postJson('/api/family-groups', ['name' => 'Other Family'])
            ->assertCreated();
        $outsiderConversationId = (int) $group3->json('family_group.conversation_id');

        return [
            'memberA' => $memberA,
            'tokenA' => $tokenA,
            'memberB' => $memberB,
            'tokenB' => $tokenB,
            'outsider' => $outsider,
            'outsiderToken' => $outsiderToken,
            'conversationId' => $conversationId,
            'secondConversationId' => $secondConversationId,
            'outsiderConversationId' => $outsiderConversationId,
        ];
    }

    public function test_persistent_replies_work_for_text_and_voice_and_reject_invalid_targets(): void
    {
        Storage::fake('local');
        Bus::fake();

        $fx = $this->seedConversations();

        $originalText = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/conversations/{$fx['conversationId']}/messages", [
                'body' => 'Maayong aga! Kaon na ta.',
            ])
            ->assertCreated();
        $originalTextId = (int) $originalText->json('message.id');

        $voice = Message::create([
            'conversation_id' => $fx['conversationId'],
            'sender_id' => $fx['memberA']->id,
            'type' => 'voice',
            'body' => null,
            'transcript' => 'Ari na kami sa balay subong.',
            'audio_path' => "voice_messages/{$fx['conversationId']}/sample.webm",
            'audio_mime_type' => 'audio/webm',
            'audio_duration_ms' => 3000,
            'audio_size_bytes' => 1024,
            'processing_status' => 'completed',
        ]);

        // Reply to text message
        $replyText = $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/conversations/{$fx['conversationId']}/messages", [
                'body' => 'Good morning! Eating now.',
                'reply_to_message_id' => $originalTextId,
            ])
            ->assertCreated();

        $replyText->assertJsonPath('message.reply_to.id', $originalTextId);
        $replyText->assertJsonPath('message.reply_to.sender_name', 'Lola Rosa');
        $replyText->assertJsonPath('message.reply_to.type', 'text');
        $replyText->assertJsonPath('message.reply_to.preview', 'Maayong aga! Kaon na ta.');

        // Reply to voice message with another voice message
        $audioFile = UploadedFile::fake()->create('reply.webm', 16, 'audio/webm');
        $replyVoice = $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->post("/api/conversations/{$fx['conversationId']}/voice-messages", [
                'audio' => $audioFile,
                'duration_ms' => 2500,
                'reply_to_message_id' => $voice->id,
            ])
            ->assertCreated();

        $replyVoice->assertJsonPath('message.reply_to.id', $voice->id);
        $replyVoice->assertJsonPath('message.reply_to.type', 'voice');
        $replyVoice->assertJsonPath('message.reply_to.preview', 'Ari na kami sa balay subong.');
        $this->assertArrayNotHasKey('audio', $replyVoice->json('message.reply_to'));

        // Reject cross-conversation reply
        $otherMsg = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/conversations/{$fx['secondConversationId']}/messages", [
                'body' => 'Different room message',
            ])
            ->assertCreated();

        $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/conversations/{$fx['conversationId']}/messages", [
                'body' => 'Cross-room reply',
                'reply_to_message_id' => $otherMsg->json('message.id'),
            ])
            ->assertStatus(422);

        // Reject replying to an unsent message
        $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/messages/{$originalTextId}/unsend")
            ->assertOk();

        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/conversations/{$fx['conversationId']}/messages", [
                'body' => 'Reply to unsent',
                'reply_to_message_id' => $originalTextId,
            ])
            ->assertStatus(422);

        // Index still shows the existing reply safely without crashing
        $index = $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->getJson("/api/conversations/{$fx['conversationId']}/messages")
            ->assertOk();

        $foundReply = collect($index->json('messages'))->firstWhere('id', $replyText->json('message.id'));
        $this->assertNotNull($foundReply);
        $this->assertSame('This message was unsent.', $foundReply['reply_to']['preview']);
        $this->assertTrue($foundReply['reply_to']['is_unsent']);
    }

    public function test_pin_and_unpin_enforces_membership_and_exposes_pinned_messages(): void
    {
        $fx = $this->seedConversations();

        $msg = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/conversations/{$fx['conversationId']}/messages", [
                'body' => 'Dinner at 6 PM tonight!',
            ])
            ->assertCreated();
        $msgId = (int) $msg->json('message.id');

        // Outsider cannot pin
        $this->withHeaders($this->authHeaders($fx['outsiderToken']))
            ->postJson("/api/messages/{$msgId}/pin")
            ->assertForbidden();

        // Member B can pin
        $pinned = $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/messages/{$msgId}/pin")
            ->assertOk();
        $pinned->assertJsonPath('message.is_pinned', true);
        $pinned->assertJsonPath('message.pinned_by.name', 'Marco');

        // Duplicate pin returns 422
        $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/messages/{$msgId}/pin")
            ->assertStatus(422);

        // Exposed in messages index and conversation list
        $messagesIndex = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->getJson("/api/conversations/{$fx['conversationId']}/messages")
            ->assertOk();
        $messagesIndex->assertJsonCount(1, 'pinned_messages');
        $messagesIndex->assertJsonPath('pinned_messages.0.id', $msgId);

        $convs = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->getJson('/api/conversations')
            ->assertOk();
        $convItem = collect($convs->json('conversations'))->firstWhere('id', $fx['conversationId']);
        $this->assertSame(1, $convItem['pinned_messages_count']);

        // Unpin
        $unpinned = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->deleteJson("/api/messages/{$msgId}/pin")
            ->assertOk();
        $unpinned->assertJsonPath('message.is_pinned', false);
        $unpinned->assertJsonPath('message.pinned_by', null);
    }

    public function test_delete_for_me_is_user_scoped_and_preserves_shared_voice_file(): void
    {
        Storage::fake('local');

        $fx = $this->seedConversations();

        $msg1 = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/conversations/{$fx['conversationId']}/messages", [
                'body' => 'First message',
            ])
            ->assertCreated();

        $audioPath = "voice_messages/{$fx['conversationId']}/shared.webm";
        Storage::disk('local')->put($audioPath, 'audio-bytes');

        $voice = Message::create([
            'conversation_id' => $fx['conversationId'],
            'sender_id' => $fx['memberA']->id,
            'type' => 'voice',
            'audio_path' => $audioPath,
            'audio_mime_type' => 'audio/webm',
            'audio_duration_ms' => 2000,
            'audio_size_bytes' => 11,
            'processing_status' => 'completed',
        ]);

        // Member B deletes the voice message for themselves
        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->deleteJson("/api/messages/{$voice->id}")
            ->assertOk();

        // Member B no longer sees it in messages or as latest_message
        $bIndex = $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->getJson("/api/conversations/{$fx['conversationId']}/messages")
            ->assertOk();
        $this->assertCount(1, $bIndex->json('messages'));
        $this->assertSame($msg1->json('message.id'), $bIndex->json('messages.0.id'));

        $bConvs = $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->getJson('/api/conversations')
            ->assertOk();
        $bConv = collect($bConvs->json('conversations'))->firstWhere('id', $fx['conversationId']);
        $this->assertSame($msg1->json('message.id'), $bConv['latest_message']['id']);

        // Member A still sees it and audio file still exists
        $aIndex = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->getJson("/api/conversations/{$fx['conversationId']}/messages")
            ->assertOk();
        $this->assertCount(2, $aIndex->json('messages'));
        Storage::disk('local')->assertExists($audioPath);
    }

    public function test_unsend_enforces_sender_and_window_and_blocks_audio_and_ai_assistant(): void
    {
        Storage::fake('local');
        Config::set('familytalk.unsend_window_minutes', 15);

        $fx = $this->seedConversations();

        $audioPath = "voice_messages/{$fx['conversationId']}/secret.webm";
        Storage::disk('local')->put($audioPath, 'secret-audio');

        $voice = Message::create([
            'conversation_id' => $fx['conversationId'],
            'sender_id' => $fx['memberA']->id,
            'type' => 'voice',
            'transcript' => 'Secret voice transcript',
            'audio_path' => $audioPath,
            'audio_mime_type' => 'audio/webm',
            'audio_duration_ms' => 2000,
            'audio_size_bytes' => 12,
            'processing_status' => 'completed',
        ]);

        MessageTranslation::create([
            'message_id' => $voice->id,
            'target_language' => 'en',
            'translated_text' => 'Secret English translation',
        ]);

        // Non-sender cannot unsend
        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/messages/{$voice->id}/unsend")
            ->assertForbidden();

        // Sender can unsend within window
        $unsent = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/messages/{$voice->id}/unsend")
            ->assertOk();

        $unsent->assertJsonPath('message.is_unsent', true);
        $unsent->assertJsonPath('message.body', 'This message was unsent.');
        $unsent->assertJsonPath('message.transcript', null);
        $unsent->assertJsonPath('message.audio', null);

        Storage::disk('local')->assertMissing($audioPath);
        $this->assertDatabaseCount('message_translations', 0);

        // Streaming audio, retrying processing, and AI Assistant are rejected
        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->get("/api/messages/{$voice->id}/audio")
            ->assertNotFound();

        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/messages/{$voice->id}/retry-processing")
            ->assertStatus(422);

        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/messages/{$voice->id}/assistant/explain")
            ->assertStatus(422);

        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/messages/{$voice->id}/assistant/suggest-replies")
            ->assertStatus(422);

        // Old message outside window cannot be unsent
        $oldMessage = Message::create([
            'conversation_id' => $fx['conversationId'],
            'sender_id' => $fx['memberA']->id,
            'type' => 'text',
            'body' => 'Sent yesterday',
        ]);
        $oldMessage->forceFill(['created_at' => now()->subMinutes(20)])->saveQuietly();

        $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/messages/{$oldMessage->id}/unsend")
            ->assertStatus(422);

        // ProcessVoiceMessageJob safely skips unsent messages
        $job = new ProcessVoiceMessageJob($voice->id);
        $job->handle(
            app(\App\Contracts\SpeechToTextService::class),
            app(\App\Contracts\TranslationService::class),
        );
        $this->assertNull($voice->fresh()->processing_status);
    }

    public function test_forward_copies_text_and_voice_safely_and_checks_membership(): void
    {
        Storage::fake('local');

        $fx = $this->seedConversations();

        $audioPath = "voice_messages/{$fx['conversationId']}/orig.webm";
        Storage::disk('local')->put($audioPath, 'voice-payload');

        $voice = Message::create([
            'conversation_id' => $fx['conversationId'],
            'sender_id' => $fx['memberB']->id,
            'type' => 'voice',
            'transcript' => 'Dal-on ko ang utan.',
            'audio_path' => $audioPath,
            'audio_mime_type' => 'audio/webm',
            'audio_duration_ms' => 3200,
            'audio_size_bytes' => 13,
            'source_language' => 'hil',
            'detected_language' => 'hil',
            'processing_status' => 'completed',
        ]);

        MessageTranslation::create([
            'message_id' => $voice->id,
            'target_language' => 'en',
            'translated_text' => 'I will bring the vegetables.',
        ]);

        // Forward to second conversation where memberA is a member
        $forwarded = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/messages/{$voice->id}/forward", [
                'destination_conversation_id' => $fx['secondConversationId'],
            ])
            ->assertCreated();

        $forwardedId = (int) $forwarded->json('message.id');
        $forwardedModel = Message::findOrFail($forwardedId);

        $this->assertSame($fx['secondConversationId'], $forwardedModel->conversation_id);
        $this->assertNotSame($audioPath, $forwardedModel->audio_path);
        Storage::disk('local')->assertExists($forwardedModel->audio_path);

        // Cannot forward to conversation where user is not a member
        $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/messages/{$voice->id}/forward", [
                'destination_conversation_id' => $fx['outsiderConversationId'],
            ])
            ->assertForbidden();

        // Cannot forward deleted-for-me message
        $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->deleteJson("/api/messages/{$voice->id}")
            ->assertOk();

        $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/messages/{$voice->id}/forward", [
                'destination_conversation_id' => $fx['secondConversationId'],
            ])
            ->assertStatus(422);
    }

    public function test_report_prevents_duplicates_and_hides_reporter_identity(): void
    {
        $fx = $this->seedConversations();

        $msg = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/conversations/{$fx['conversationId']}/messages", [
                'body' => 'Suspicious link',
            ])
            ->assertCreated();
        $msgId = (int) $msg->json('message.id');

        // Invalid reason rejected
        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/messages/{$msgId}/report", [
                'reason' => 'not_a_real_reason',
            ])
            ->assertStatus(422);

        // Valid report succeeds
        $report = $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/messages/{$msgId}/report", [
                'reason' => 'spam',
                'details' => 'Unwanted promo link',
            ])
            ->assertCreated();

        $this->assertArrayNotHasKey('reporter_id', $report->json('report'));
        $this->assertDatabaseHas(MessageReport::class, [
            'message_id' => $msgId,
            'reporter_id' => $fx['memberB']->id,
            'reason' => 'spam',
        ]);

        // Duplicate report rejected
        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/messages/{$msgId}/report", [
                'reason' => 'spam',
            ])
            ->assertStatus(422);

        // Conversation message index does not expose reports or reporter_id
        $index = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->getJson("/api/conversations/{$fx['conversationId']}/messages")
            ->assertOk();
        $first = $index->json('messages.0');
        $this->assertArrayNotHasKey('reports', $first);
        $this->assertArrayNotHasKey('reporter_id', $first);
    }

    public function test_reminders_require_future_date_and_membership(): void
    {
        $fx = $this->seedConversations();

        $msg = $this->withHeaders($this->authHeaders($fx['tokenA']))
            ->postJson("/api/conversations/{$fx['conversationId']}/messages", [
                'body' => 'Pay water bill tomorrow',
            ])
            ->assertCreated();
        $msgId = (int) $msg->json('message.id');

        // Past date rejected
        $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/messages/{$msgId}/reminders", [
                'remind_at' => now()->subHour()->toIso8601String(),
                'note' => 'Too late',
            ])
            ->assertStatus(422);

        // Outsider rejected
        $this->withHeaders($this->authHeaders($fx['outsiderToken']))
            ->postJson("/api/messages/{$msgId}/reminders", [
                'remind_at' => now()->addHour()->toIso8601String(),
            ])
            ->assertForbidden();

        // Valid reminder created
        $future = now()->addHours(2)->toIso8601String();
        $res = $this->withHeaders($this->authHeaders($fx['tokenB']))
            ->postJson("/api/messages/{$msgId}/reminders", [
                'remind_at' => $future,
                'note' => 'Check receipt',
            ])
            ->assertCreated();

        $res->assertJsonPath('reminder.message_id', $msgId);
        $res->assertJsonPath('reminder.note', 'Check receipt');
        $this->assertDatabaseHas(MessageReminder::class, [
            'message_id' => $msgId,
            'user_id' => $fx['memberB']->id,
            'note' => 'Check receipt',
        ]);
    }
}
