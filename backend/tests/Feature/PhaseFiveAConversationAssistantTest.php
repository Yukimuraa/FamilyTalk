<?php

namespace Tests\Feature;

use App\Models\Conversation;
use App\Models\Message;
use App\Models\MessageTranslation;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\Request as HttpClientRequest;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class PhaseFiveAConversationAssistantTest extends TestCase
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
     *     otherConversationId: int
     * }
     */
    private function seedConversations(): array
    {
        $memberA = User::factory()->create([
            'name' => 'Lola Rosa',
            'email' => 'lola.secret@example.com',
            'preferred_language' => 'hil',
        ]);
        $memberB = User::factory()->create([
            'name' => 'Kevin Cruz',
            'email' => 'kevin.secret@example.com',
            'preferred_language' => 'en',
        ]);
        $outsider = User::factory()->create([
            'name' => 'Outsider',
            'email' => 'outsider@example.com',
            'preferred_language' => 'fil',
        ]);

        $tokenA = $memberA->createToken('a')->plainTextToken;
        $tokenB = $memberB->createToken('b')->plainTextToken;
        $outsiderToken = $outsider->createToken('o')->plainTextToken;

        $groupRes = $this->postJson('/api/family-groups', [
            'name' => 'Cruz Family',
        ], $this->authHeaders($tokenA))->assertCreated();

        $code = $groupRes->json('family_group.invitation_code');
        $conversationId = (int) $groupRes->json('family_group.conversation_id');

        $this->postJson('/api/family-groups/join', [
            'invitation_code' => $code,
        ], $this->authHeaders($tokenB))->assertOk();

        $otherGroupRes = $this->postJson('/api/family-groups', [
            'name' => 'Other Family',
        ], $this->authHeaders($outsiderToken))->assertCreated();
        $otherConversationId = (int) $otherGroupRes->json('family_group.conversation_id');

        return compact(
            'memberA',
            'tokenA',
            'memberB',
            'tokenB',
            'outsider',
            'outsiderToken',
            'conversationId',
            'otherConversationId',
        );
    }

    public function test_guest_and_non_member_access_are_rejected_on_all_assistant_endpoints(): void
    {
        $env = $this->seedConversations();

        $message = Message::create([
            'conversation_id' => $env['conversationId'],
            'sender_id' => $env['memberA']->id,
            'type' => 'text',
            'body' => 'Maayong aga!',
            'source_language' => 'hil',
        ]);

        // Unauthenticated requests
        $this->app['auth']->forgetGuards();
        $this->postJson("/api/messages/{$message->id}/assistant/explain")->assertUnauthorized();
        $this->postJson("/api/messages/{$message->id}/assistant/suggest-replies")->assertUnauthorized();
        $this->postJson("/api/conversations/{$env['conversationId']}/assistant/rewrite", [
            'draft' => 'Hello',
        ])->assertUnauthorized();

        // Non-member requests
        $this->postJson("/api/messages/{$message->id}/assistant/explain", [], $this->authHeaders($env['outsiderToken']))
            ->assertForbidden();
        $this->postJson("/api/messages/{$message->id}/assistant/suggest-replies", [], $this->authHeaders($env['outsiderToken']))
            ->assertForbidden();
        $this->postJson("/api/conversations/{$env['conversationId']}/assistant/rewrite", [
            'draft' => 'Hello',
        ], $this->authHeaders($env['outsiderToken']))->assertForbidden();
    }

    public function test_explain_supports_text_and_transcribed_voice_messages_across_languages(): void
    {
        config()->set('services.gemini.api_key', 'secret-gemini-key');
        config()->set('services.gemini.model', 'gemini-3.5-flash-lite');

        $env = $this->seedConversations();

        $textMsg = Message::create([
            'conversation_id' => $env['conversationId'],
            'sender_id' => $env['memberA']->id,
            'type' => 'text',
            'body' => 'Kaon na ta, Kevin!',
            'source_language' => 'hil',
        ]);

        $voiceMsg = Message::create([
            'conversation_id' => $env['conversationId'],
            'sender_id' => $env['memberA']->id,
            'type' => 'voice',
            'body' => null,
            'transcript' => 'Palihog ko bakal sang tinapay.',
            'audio_path' => 'voice_messages/1/sample.webm',
            'audio_mime_type' => 'audio/webm',
            'audio_duration_ms' => 3200,
            'audio_size_bytes' => 1234,
            'source_language' => 'hil',
            'detected_language' => 'hil',
            'processing_status' => 'completed',
        ]);

        // Add a translation to ensure explain uses ONLY the original transcript for voice messages.
        MessageTranslation::create([
            'message_id' => $voiceMsg->id,
            'target_language' => 'en',
            'translated_text' => 'TRANSLATED_TEXT_SHOULD_NOT_BE_SENT',
            'model' => 'gemini-3.5-flash-lite',
        ]);

        $pendingVoice = Message::create([
            'conversation_id' => $env['conversationId'],
            'sender_id' => $env['memberA']->id,
            'type' => 'voice',
            'body' => null,
            'transcript' => null,
            'audio_path' => 'voice_messages/1/pending.webm',
            'audio_mime_type' => 'audio/webm',
            'audio_duration_ms' => 2000,
            'audio_size_bytes' => 500,
            'processing_status' => 'pending',
        ]);

        Http::fake([
            'generativelanguage.googleapis.com/*' => Http::sequence()
                ->push([
                    'candidates' => [[
                        'content' => [
                            'parts' => [[
                                'text' => json_encode([
                                    'explanation' => 'Lola Rosa is inviting you to eat now.',
                                    'key_phrases' => [
                                        ['phrase' => 'Kaon na ta', 'meaning' => 'Let us eat now (Hiligaynon).'],
                                    ],
                                ]),
                            ]],
                        ],
                    ]],
                    'usageMetadata' => ['promptTokenCount' => 45, 'candidatesTokenCount' => 22],
                ], 200)
                ->push([
                    'candidates' => [[
                        'content' => [
                            'parts' => [[
                                'text' => json_encode([
                                    'explanation' => 'Pakiusap na bumili ng tinapay.',
                                    'key_phrases' => [
                                        ['phrase' => 'Palihog ko bakal', 'meaning' => 'Please buy for me (Hiligaynon).'],
                                    ],
                                ]),
                            ]],
                        ],
                    ]],
                    'usageMetadata' => ['promptTokenCount' => 50, 'candidatesTokenCount' => 25],
                ], 200),
        ]);

        // Unprocessed voice message returns 422 without calling Gemini.
        $this->postJson(
            "/api/messages/{$pendingVoice->id}/assistant/explain",
            ['mode' => 'simpler', 'target_language' => 'en'],
            $this->authHeaders($env['tokenB']),
        )->assertStatus(422);

        // Text message (slang mode -> en)
        $this->postJson(
            "/api/messages/{$textMsg->id}/assistant/explain",
            ['mode' => 'slang', 'target_language' => 'en'],
            $this->authHeaders($env['tokenB']),
        )
            ->assertOk()
            ->assertJsonPath('mode', 'slang')
            ->assertJsonPath('target_language', 'en')
            ->assertJsonPath('explanation', 'Lola Rosa is inviting you to eat now.')
            ->assertJsonPath('key_phrases.0.phrase', 'Kaon na ta');

        // Transcribed voice message (simpler mode -> fil)
        $this->postJson(
            "/api/messages/{$voiceMsg->id}/assistant/explain",
            ['mode' => 'simpler', 'target_language' => 'fil'],
            $this->authHeaders($env['tokenB']),
        )
            ->assertOk()
            ->assertJsonPath('mode', 'simpler')
            ->assertJsonPath('target_language', 'fil')
            ->assertJsonPath('explanation', 'Pakiusap na bumili ng tinapay.');

        Http::assertSentCount(2);
        Http::assertSent(function (HttpClientRequest $request): bool {
            $body = json_encode($request->data()) ?: '';
            if (str_contains($body, 'TRANSLATED_TEXT_SHOULD_NOT_BE_SENT')) {
                return false;
            }
            if (str_contains($body, 'lola.secret@example.com') || str_contains($body, 'secret-gemini-key')) {
                return false;
            }

            return str_contains($request->url(), 'gemini-3.5-flash-lite:generateContent')
                && $request->hasHeader('x-goog-api-key', 'secret-gemini-key');
        });
    }

    public function test_suggest_replies_limits_context_to_five_same_conversation_messages_and_never_auto_sends(): void
    {
        config()->set('services.gemini.api_key', 'secret-gemini-key');
        config()->set('services.gemini.model', 'gemini-3.5-flash-lite');

        $env = $this->seedConversations();

        // Leak guard: private message in a completely different conversation.
        Message::create([
            'conversation_id' => $env['otherConversationId'],
            'sender_id' => $env['outsider']->id,
            'type' => 'text',
            'body' => 'OTHER_FAMILY_TOP_SECRET',
            'source_language' => 'en',
        ]);

        // Create 7 preceding messages in target conversation (only last 5 should be sent).
        for ($i = 1; $i <= 7; $i++) {
            Message::create([
                'conversation_id' => $env['conversationId'],
                'sender_id' => $i % 2 === 0 ? $env['memberB']->id : $env['memberA']->id,
                'type' => 'text',
                'body' => "Context message #$i",
                'source_language' => 'en',
            ]);
        }

        $targetMsg = Message::create([
            'conversation_id' => $env['conversationId'],
            'sender_id' => $env['memberA']->id,
            'type' => 'text',
            'body' => 'Anong oras ka mauli subong?',
            'source_language' => 'hil',
        ]);

        $messageCountBefore = Message::count();

        Http::fake([
            'generativelanguage.googleapis.com/*' => Http::response([
                'candidates' => [[
                    'content' => [
                        'parts' => [[
                            'text' => json_encode([
                                'suggestions' => [
                                    ['reply' => 'Mga alas sais ko mauli, Lola.', 'tone' => 'warm'],
                                    ['reply' => 'Pabalik na ko karon mga 6 PM.', 'tone' => 'warm'],
                                ],
                            ]),
                        ]],
                    ],
                ]],
            ], 200),
        ]);

        $this->postJson(
            "/api/messages/{$targetMsg->id}/assistant/suggest-replies",
            ['target_language' => 'hil', 'tone' => 'warm'],
            $this->authHeaders($env['tokenB']),
        )
            ->assertOk()
            ->assertJsonPath('target_language', 'hil')
            ->assertJsonCount(2, 'suggestions')
            ->assertJsonPath('suggestions.0.reply', 'Mga alas sais ko mauli, Lola.');

        // Never automatically creates or sends a message.
        $this->assertSame($messageCountBefore, Message::count());

        Http::assertSent(function (HttpClientRequest $request): bool {
            $prompt = (string) ($request->data()['contents'][0]['parts'][0]['text'] ?? '');

            return str_contains($prompt, 'Context message #3')
                && str_contains($prompt, 'Context message #7')
                && ! str_contains($prompt, 'Context message #1')
                && ! str_contains($prompt, 'Context message #2')
                && ! str_contains($prompt, 'OTHER_FAMILY_TOP_SECRET')
                && ! str_contains($prompt, 'kevin.secret@example.com')
                && ! str_contains($prompt, 'lola.secret@example.com');
        });
    }

    public function test_rewrite_supports_tones_and_languages_without_creating_messages(): void
    {
        config()->set('services.gemini.api_key', 'secret-gemini-key');
        config()->set('services.gemini.model', 'gemini-3.5-flash-lite');

        $env = $this->seedConversations();
        $countBefore = Message::count();

        Http::fake([
            'generativelanguage.googleapis.com/*' => Http::response([
                'candidates' => [[
                    'content' => [
                        'parts' => [[
                            'text' => json_encode([
                                'rewritten_text' => 'Hi! Checking in when you have a free moment.',
                            ]),
                        ]],
                    ],
                ]],
            ], 200),
        ]);

        $this->postJson(
            "/api/conversations/{$env['conversationId']}/assistant/rewrite",
            [
                'draft' => 'Why no reply?',
                'tone' => 'polite',
                'target_language' => 'en',
            ],
            $this->authHeaders($env['tokenB']),
        )
            ->assertOk()
            ->assertJsonPath('rewritten_text', 'Hi! Checking in when you have a free moment.')
            ->assertJsonPath('tone', 'polite')
            ->assertJsonPath('target_language', 'en');

        $this->assertSame($countBefore, Message::count());
    }

    public function test_provider_errors_quota_timeouts_and_malformed_json_are_handled_cleanly(): void
    {
        $env = $this->seedConversations();
        $msg = Message::create([
            'conversation_id' => $env['conversationId'],
            'sender_id' => $env['memberA']->id,
            'type' => 'text',
            'body' => 'Kamusta ka?',
            'source_language' => 'hil',
        ]);

        // 1. Missing API key -> 503
        config()->set('services.gemini.api_key', '');
        $this->postJson(
            "/api/messages/{$msg->id}/assistant/explain",
            ['target_language' => 'en'],
            $this->authHeaders($env['tokenB']),
        )->assertStatus(503);

        // 2-5. Quota exhaustion (429), Provider 500 -> 503, Malformed JSON -> 502, Timeout -> 504
        config()->set('services.gemini.api_key', 'secret-gemini-key');
        $call = 0;
        Http::fake(function () use (&$call) {
            $call++;

            return match ($call) {
                1 => Http::response(['error' => ['message' => 'Quota exceeded']], 429),
                2 => Http::response(['error' => ['message' => 'Internal error']], 500),
                3 => Http::response([
                    'candidates' => [[
                        'content' => [
                            'parts' => [['text' => 'not-valid-json']],
                        ],
                    ]],
                ], 200),
                default => throw new ConnectionException('cURL error 28: Operation timed out'),
            };
        });

        $this->postJson(
            "/api/messages/{$msg->id}/assistant/explain",
            ['target_language' => 'en'],
            $this->authHeaders($env['tokenB']),
        )->assertStatus(429);

        $this->postJson(
            "/api/conversations/{$env['conversationId']}/assistant/rewrite",
            ['draft' => 'Test', 'tone' => 'friendly', 'target_language' => 'fil'],
            $this->authHeaders($env['tokenB']),
        )->assertStatus(503);

        $this->postJson(
            "/api/messages/{$msg->id}/assistant/suggest-replies",
            ['target_language' => 'en'],
            $this->authHeaders($env['tokenB']),
        )->assertStatus(502);

        $res = $this->postJson(
            "/api/messages/{$msg->id}/assistant/explain",
            ['target_language' => 'en'],
            $this->authHeaders($env['tokenB']),
        )->assertStatus(504);

        $this->assertStringNotContainsString('secret-gemini-key', $res->getContent() ?: '');
    }
}
