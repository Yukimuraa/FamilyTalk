<?php

namespace Tests\Feature;

use App\Contracts\SpeechToTextService;
use App\Contracts\TranslationService;
use App\Jobs\ProcessVoiceMessageJob;
use App\Models\Message;
use App\Models\MessageTranslation;
use App\Models\User;
use App\Services\AI\TranscriptionResult;
use App\Services\AI\TranslationResult;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class PhaseSixBReliabilitySecurityTest extends TestCase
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

    public function test_voice_job_does_not_restore_data_when_unsent_mid_processing_or_on_failed(): void
    {
        Storage::fake('local');

        $sender = User::factory()->create(['preferred_language' => 'hil']);
        $listener = User::factory()->create(['preferred_language' => 'en']);
        $senderToken = $sender->createToken('sender')->plainTextToken;
        $listenerToken = $listener->createToken('listener')->plainTextToken;

        $group = $this->withHeaders($this->authHeaders($senderToken))
            ->postJson('/api/family-groups', ['name' => 'Test Family'])
            ->assertCreated();
        $code = $group->json('family_group.invitation_code');
        $conversationId = (int) $group->json('family_group.conversation_id');

        $this->withHeaders($this->authHeaders($listenerToken))
            ->postJson('/api/family-groups/join', ['invitation_code' => $code])
            ->assertOk();

        $audioPath = "voice_messages/{$conversationId}/race.webm";
        Storage::disk('local')->put($audioPath, 'audio-bytes');

        $voice = Message::create([
            'conversation_id' => $conversationId,
            'sender_id' => $sender->id,
            'type' => 'voice',
            'audio_path' => $audioPath,
            'audio_mime_type' => 'audio/webm',
            'audio_duration_ms' => 2500,
            'audio_size_bytes' => 11,
            'source_language' => 'hil',
            'processing_status' => 'pending',
        ]);

        $stt = new FakeUnsendMidSttService($voice->id, $audioPath);
        $translator = new FakePhaseSixBTranslationService;

        $job = new ProcessVoiceMessageJob($voice->id);
        $job->handle($stt, $translator);

        $fresh = $voice->fresh();
        $this->assertNotNull($fresh->unsent_at);
        $this->assertNull($fresh->transcript);
        $this->assertNull($fresh->detected_language);
        $this->assertNull($fresh->processing_status);
        $this->assertNull($fresh->audio_path);
        $this->assertDatabaseCount('message_translations', 0);

        // failed() handler must also leave unsent messages untouched
        $job->failed(new \RuntimeException('Simulated failure'));
        $afterFailed = $voice->fresh();
        $this->assertNull($afterFailed->processing_status);
        $this->assertNull($afterFailed->processing_error);
    }

    public function test_forward_voice_preserves_provider_generates_missing_destination_languages_and_cleans_up_on_error(): void
    {
        Storage::fake('local');

        $userA = User::factory()->create(['preferred_language' => 'hil']);
        $userB = User::factory()->create(['preferred_language' => 'en']);
        $userC = User::factory()->create(['preferred_language' => 'fil']);

        $tokenA = $userA->createToken('a')->plainTextToken;
        $tokenB = $userB->createToken('b')->plainTextToken;
        $tokenC = $userC->createToken('c')->plainTextToken;

        // Source conversation: userA (hil) + userB (en)
        $g1 = $this->withHeaders($this->authHeaders($tokenA))
            ->postJson('/api/family-groups', ['name' => 'Source Group'])
            ->assertCreated();
        $conv1Id = (int) $g1->json('family_group.conversation_id');
        $this->withHeaders($this->authHeaders($tokenB))
            ->postJson('/api/family-groups/join', ['invitation_code' => $g1->json('family_group.invitation_code')])
            ->assertOk();

        // Destination conversation: userA (hil) + userB (en) + userC (fil)
        $g2 = $this->withHeaders($this->authHeaders($tokenA))
            ->postJson('/api/family-groups', ['name' => 'Dest Group'])
            ->assertCreated();
        $conv2Id = (int) $g2->json('family_group.conversation_id');
        $this->withHeaders($this->authHeaders($tokenB))
            ->postJson('/api/family-groups/join', ['invitation_code' => $g2->json('family_group.invitation_code')])
            ->assertOk();
        $this->withHeaders($this->authHeaders($tokenC))
            ->postJson('/api/family-groups/join', ['invitation_code' => $g2->json('family_group.invitation_code')])
            ->assertOk();

        $origPath = "voice_messages/{$conv1Id}/orig.webm";
        Storage::disk('local')->put($origPath, 'audio-payload');

        $voice = Message::create([
            'conversation_id' => $conv1Id,
            'sender_id' => $userA->id,
            'type' => 'voice',
            'transcript' => 'Maayong aga sa inyo tanan.',
            'audio_path' => $origPath,
            'audio_mime_type' => 'audio/webm',
            'audio_duration_ms' => 2200,
            'audio_size_bytes' => 13,
            'source_language' => 'hil',
            'detected_language' => 'hil',
            'processing_status' => 'completed',
            'processed_at' => now(),
        ]);

        MessageTranslation::create([
            'message_id' => $voice->id,
            'target_language' => 'en',
            'translated_text' => 'Good morning to everyone.',
            'provider' => 'gemini-2.5-flash',
        ]);

        $fakeTranslator = new FakePhaseSixBTranslationService;
        $this->app->instance(TranslationService::class, $fakeTranslator);

        $forwarded = $this->withHeaders($this->authHeaders($tokenA))
            ->postJson("/api/messages/{$voice->id}/forward", [
                'destination_conversation_id' => $conv2Id,
            ])
            ->assertCreated();

        $forwardedId = (int) $forwarded->json('message.id');

        // Only 'fil' should be generated; 'en' is preserved without duplication
        $this->assertSame(['fil'], $fakeTranslator->calls);

        $this->assertDatabaseHas('message_translations', [
            'message_id' => $forwardedId,
            'target_language' => 'en',
            'translated_text' => 'Good morning to everyone.',
            'provider' => 'gemini-2.5-flash',
        ]);
        $this->assertDatabaseHas('message_translations', [
            'message_id' => $forwardedId,
            'target_language' => 'fil',
            'translated_text' => 'Magandang umaga sa inyong lahat.',
            'provider' => 'gemini-2.5-flash',
        ]);

        // Cleanup check if DB transaction fails while forwarding
        $filesBefore = Storage::disk('local')->allFiles("voice_messages/{$conv2Id}");
        Message::creating(function () {
            throw new \RuntimeException('Simulated DB error');
        });
        try {
            $this->withHeaders($this->authHeaders($tokenA))
                ->postJson("/api/messages/{$voice->id}/forward", [
                    'destination_conversation_id' => $conv2Id,
                ])
                ->assertStatus(500);
        } finally {
            Message::flushEventListeners();
        }
        $filesAfter = Storage::disk('local')->allFiles("voice_messages/{$conv2Id}");
        $this->assertSame($filesBefore, $filesAfter);
    }

    public function test_rate_limiting_protects_register_login_and_family_group_join_with_429(): void
    {
        $user = User::factory()->create([
            'email' => 'rate@example.com',
            'password' => 'password123',
        ]);

        // Login allows 5/min per IP+email, 6th returns 429
        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/login', [
                'email' => 'rate@example.com',
                'password' => 'wrong-password',
            ])->assertStatus(401);
        }
        $this->postJson('/api/login', [
            'email' => 'rate@example.com',
            'password' => 'wrong-password',
        ])->assertStatus(429);

        // Register allows 10/min per IP, 11th returns 429
        for ($i = 0; $i < 10; $i++) {
            $this->postJson('/api/register', [
                'name' => "User $i",
                'email' => "user{$i}@example.com",
                'password' => 'password123',
                'password_confirmation' => 'password123',
            ])->assertCreated();
        }
        $this->postJson('/api/register', [
            'name' => 'User 11',
            'email' => 'user11@example.com',
            'password' => 'password123',
            'password_confirmation' => 'password123',
        ])->assertStatus(429);

        // Join allows 10/min per authenticated user, 11th returns 429
        $token = $user->createToken('test')->plainTextToken;
        for ($i = 0; $i < 10; $i++) {
            $this->withHeaders($this->authHeaders($token))
                ->postJson('/api/family-groups/join', [
                    'invitation_code' => 'BADCODE1',
                ])
                ->assertStatus(422);
        }
        $this->withHeaders($this->authHeaders($token))
            ->postJson('/api/family-groups/join', [
                'invitation_code' => 'BADCODE1',
            ])
            ->assertStatus(429);

        // Normal authenticated endpoints remain unaffected by join/login limits
        $this->withHeaders($this->authHeaders($token))
            ->getJson('/api/conversations')
            ->assertOk();
    }
}

class FakeUnsendMidSttService implements SpeechToTextService
{
    public function __construct(
        private readonly int $messageId,
        private readonly string $audioPath,
    ) {}

    public function transcribe(string $absolutePath, string $mimeType, ?string $languageHint = null): TranscriptionResult
    {
        Message::query()->whereKey($this->messageId)->update([
            'body' => null,
            'transcript' => null,
            'detected_language' => null,
            'processing_status' => null,
            'audio_path' => null,
            'unsent_at' => now(),
        ]);
        Storage::disk('local')->delete($this->audioPath);

        return new TranscriptionResult(
            text: 'Should never persist',
            detectedLanguage: 'hil',
            model: 'gemini-2.5-flash',
        );
    }
}

class FakePhaseSixBTranslationService implements TranslationService
{
    /** @var array<int, string> */
    public array $calls = [];

    public function translate(string $text, ?string $sourceLanguage, string $targetLanguage): TranslationResult
    {
        $this->calls[] = $targetLanguage;

        return new TranslationResult(
            translatedText: 'Magandang umaga sa inyong lahat.',
            sourceLanguage: $sourceLanguage ?? 'mixed',
            targetLanguage: $targetLanguage,
            model: 'gemini-2.5-flash',
        );
    }
}
