<?php

namespace Tests\Feature;

use App\Contracts\SpeechToTextService;
use App\Contracts\TranslationService;
use App\Jobs\ProcessVoiceMessageJob;
use App\Models\Message;
use App\Models\User;
use App\Services\AI\GeminiTranslationService;
use App\Services\AI\SpeechToTextException;
use App\Services\AI\TranscriptionResult;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class PhaseFourBTranscriptionTranslationTest extends TestCase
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

    public function test_voice_upload_queues_job_and_job_transcribes_and_translates_for_multiple_languages(): void
    {
        Queue::fake();
        Storage::fake('local');
        config()->set('services.gemini.api_key', 'test-secret-key');
        config()->set('services.gemini.model', 'gemini-3.5-flash-lite');

        $lola = User::factory()->create(['name' => 'Lola Rosa', 'preferred_language' => 'hil']);
        $kevin = User::factory()->create(['name' => 'Kevin', 'preferred_language' => 'en']);
        $mama = User::factory()->create(['name' => 'Mama', 'preferred_language' => 'fil']);

        $lolaToken = $lola->createToken('lola')->plainTextToken;
        $kevinToken = $kevin->createToken('kevin')->plainTextToken;
        $mamaToken = $mama->createToken('mama')->plainTextToken;

        $groupRes = $this->postJson('/api/family-groups', [
            'name' => 'Cruz Family',
        ], $this->authHeaders($lolaToken));
        $code = $groupRes->json('family_group.invitation_code');
        $conversationId = $groupRes->json('family_group.conversation_id');

        $this->postJson('/api/family-groups/join', ['invitation_code' => $code], $this->authHeaders($kevinToken))->assertOk();
        $this->postJson('/api/family-groups/join', ['invitation_code' => $code], $this->authHeaders($mamaToken))->assertOk();

        $upload = $this->post("/api/conversations/$conversationId/voice-messages", [
            'audio' => UploadedFile::fake()->create('hil.m4a', 24, 'audio/mp4'),
            'duration_ms' => 5000,
        ], $this->authHeaders($lolaToken));

        $upload->assertCreated()
            ->assertJsonPath('message.processing_status', 'pending');

        Queue::assertPushed(ProcessVoiceMessageJob::class);

        $messageId = $upload->json('message.id');

        // Fake STT preserving Hiligaynon verbatim and using sender's hint.
        $this->app->instance(SpeechToTextService::class, new class implements SpeechToTextService {
            public function transcribe(string $absolutePath, string $mimeType, ?string $languageHint = null): TranscriptionResult
            {
                if ($languageHint !== 'hil') {
                    throw new SpeechToTextException('Expected sender language hint hil.');
                }

                return new TranscriptionResult(
                    text: 'Maayong aga sa inyo tanan.',
                    detectedLanguage: 'hil',
                    model: 'gemini-3.5-flash-lite',
                );
            }
        });

        // Fake Gemini Translation responses for en and fil.
        Http::fake([
            'generativelanguage.googleapis.com/*' => Http::sequence()
                ->push([
                    'candidates' => [[
                        'content' => [
                            'parts' => [[
                                'text' => json_encode(['translated_text' => 'Good morning to all of you.']),
                            ]],
                        ],
                    ]],
                ], 200)
                ->push([
                    'candidates' => [[
                        'content' => [
                            'parts' => [[
                                'text' => json_encode(['translated_text' => 'Magandang umaga sa inyong lahat.']),
                            ]],
                        ],
                    ]],
                ], 200),
        ]);

        $job = new ProcessVoiceMessageJob($messageId);
        $job->handle(app(SpeechToTextService::class), app(TranslationService::class));

        $message = Message::with('translations')->findOrFail($messageId);
        $this->assertSame('completed', $message->processing_status);
        $this->assertSame('Maayong aga sa inyo tanan.', $message->transcript);
        $this->assertSame('hil', $message->detected_language);
        $this->assertCount(2, $message->translations);

        // Kevin (en) sees English translation + original transcript.
        $kevinMessages = $this->getJson("/api/conversations/$conversationId/messages", $this->authHeaders($kevinToken));
        $kevinMessages->assertOk()
            ->assertJsonPath('messages.0.transcript', 'Maayong aga sa inyo tanan.')
            ->assertJsonPath('messages.0.detected_language', 'hil')
            ->assertJsonPath('messages.0.processing_status', 'completed')
            ->assertJsonPath('messages.0.translation.target_language', 'en')
            ->assertJsonPath('messages.0.translation.text', 'Good morning to all of you.');

        // Mama (fil) sees Filipino translation + original transcript.
        $mamaMessages = $this->getJson("/api/conversations/$conversationId/messages", $this->authHeaders($mamaToken));
        $mamaMessages->assertOk()
            ->assertJsonPath('messages.0.translation.target_language', 'fil')
            ->assertJsonPath('messages.0.translation.text', 'Magandang umaga sa inyong lahat.');

        $this->assertStringNotContainsString('test-secret-key', $kevinMessages->getContent());
    }

    public function test_mixed_language_message_translates_into_all_member_languages(): void
    {
        Queue::fake();
        Storage::fake('local');
        config()->set('services.gemini.api_key', 'test-secret-key');
        config()->set('services.gemini.model', 'gemini-3.5-flash-lite');

        $speaker = User::factory()->create(['preferred_language' => 'hil']);
        $englishMember = User::factory()->create(['preferred_language' => 'en']);

        $speakerToken = $speaker->createToken('s')->plainTextToken;
        $engToken = $englishMember->createToken('e')->plainTextToken;

        $groupRes = $this->postJson('/api/family-groups', ['name' => 'Mixed Group'], $this->authHeaders($speakerToken));
        $code = $groupRes->json('family_group.invitation_code');
        $conversationId = $groupRes->json('family_group.conversation_id');
        $this->postJson('/api/family-groups/join', ['invitation_code' => $code], $this->authHeaders($engToken))->assertOk();

        $upload = $this->post("/api/conversations/$conversationId/voice-messages", [
            'audio' => UploadedFile::fake()->create('mixed.webm', 16, 'audio/webm'),
            'duration_ms' => 3000,
        ], $this->authHeaders($speakerToken))->assertCreated();

        $messageId = $upload->json('message.id');

        $this->app->instance(SpeechToTextService::class, new class implements SpeechToTextService {
            public function transcribe(string $absolutePath, string $mimeType, ?string $languageHint = null): TranscriptionResult
            {
                return new TranscriptionResult(
                    text: 'Maadto ko sa tindahan later.',
                    detectedLanguage: 'mixed',
                    model: 'gemini-3.5-flash-lite',
                );
            }
        });

        Http::fake([
            'generativelanguage.googleapis.com/*' => Http::response([
                'candidates' => [[
                    'content' => [
                        'parts' => [[
                            'text' => json_encode(['translated_text' => 'Translated text']),
                        ]],
                    ],
                ]],
            ], 200),
        ]);

        (new ProcessVoiceMessageJob($messageId))->handle(
            app(SpeechToTextService::class),
            new GeminiTranslationService
        );

        $message = Message::with('translations')->findOrFail($messageId);
        $this->assertSame('mixed', $message->detected_language);
        $this->assertCount(2, $message->translations);
    }

    public function test_job_failure_sets_error_status_and_retry_endpoint_requeues_for_participants_only(): void
    {
        Queue::fake();
        Storage::fake('local');

        $owner = User::factory()->create(['preferred_language' => 'en']);
        $outsider = User::factory()->create(['preferred_language' => 'en']);

        $ownerToken = $owner->createToken('owner')->plainTextToken;
        $outsiderToken = $outsider->createToken('outsider')->plainTextToken;

        $groupRes = $this->postJson('/api/family-groups', ['name' => 'Retry Group'], $this->authHeaders($ownerToken));
        $conversationId = $groupRes->json('family_group.conversation_id');

        $upload = $this->post("/api/conversations/$conversationId/voice-messages", [
            'audio' => UploadedFile::fake()->create('clip.webm', 16, 'audio/webm'),
            'duration_ms' => 2500,
        ], $this->authHeaders($ownerToken))->assertCreated();

        $messageId = $upload->json('message.id');

        $this->app->instance(SpeechToTextService::class, new class implements SpeechToTextService {
            public function transcribe(string $absolutePath, string $mimeType, ?string $languageHint = null): TranscriptionResult
            {
                throw new SpeechToTextException('Temporary provider timeout.');
            }
        });

        try {
            (new ProcessVoiceMessageJob($messageId))->handle(
                app(SpeechToTextService::class),
                app(TranslationService::class)
            );
            $this->fail('Expected SpeechToTextException to be rethrown for queue retry.');
        } catch (SpeechToTextException $e) {
            $this->assertSame('Temporary provider timeout.', $e->getMessage());
        }

        $failed = Message::findOrFail($messageId);
        $this->assertSame('failed', $failed->processing_status);
        $this->assertSame('Temporary provider timeout.', $failed->processing_error);

        $this->postJson("/api/messages/$messageId/retry-processing", [], $this->authHeaders($outsiderToken))
            ->assertForbidden();

        $retry = $this->postJson("/api/messages/$messageId/retry-processing", [], $this->authHeaders($ownerToken));
        $retry->assertStatus(202)
            ->assertJsonPath('message.processing_status', 'pending')
            ->assertJsonPath('message.processing_error', null);

        Queue::assertPushed(ProcessVoiceMessageJob::class, 2);
    }
}
