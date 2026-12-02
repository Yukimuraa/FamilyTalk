<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Queue;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class ApiPhaseThreeTest extends TestCase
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

    public function test_member_can_upload_and_retrieve_private_voice_message(): void
    {
        Queue::fake();
        Storage::fake('local');

        $owner = User::factory()->create(['name' => 'Lola Rosa', 'preferred_language' => 'hil']);
        $member = User::factory()->create(['name' => 'Kevin', 'preferred_language' => 'en']);

        $ownerToken = $owner->createToken('owner')->plainTextToken;
        $memberToken = $member->createToken('member')->plainTextToken;

        $groupRes = $this->postJson('/api/family-groups', [
            'name' => 'Iloilo Circle',
        ], $this->authHeaders($ownerToken));

        $code = $groupRes->json('family_group.invitation_code');
        $conversationId = $groupRes->json('family_group.conversation_id');

        $this->postJson('/api/family-groups/join', [
            'invitation_code' => $code,
        ], $this->authHeaders($memberToken))->assertOk();

        $fakeWebm = UploadedFile::fake()->create('client_evil_name.exe', 32, 'audio/webm');

        $upload = $this->post("/api/conversations/$conversationId/voice-messages", [
            'audio' => $fakeWebm,
            'duration_ms' => 4200,
            'sender_id' => $owner->id, // Must be ignored.
        ], $this->authHeaders($memberToken));

        $upload->assertCreated()
            ->assertJsonPath('message.type', 'voice')
            ->assertJsonPath('message.sender.id', $member->id)
            ->assertJsonPath('message.audio.mime_type', 'audio/webm')
            ->assertJsonPath('message.audio.duration_ms', 4200);

        $messageId = $upload->json('message.id');

        $storedFiles = Storage::disk('local')->files("voice_messages/$conversationId");
        $this->assertCount(1, $storedFiles);
        $this->assertStringEndsWith('.webm', $storedFiles[0]);
        $this->assertStringNotContainsString('client_evil_name', $storedFiles[0]);

        $stream = $this->get("/api/messages/$messageId/audio", $this->authHeaders($ownerToken));
        $stream->assertOk();
        $this->assertStringStartsWith('audio/webm', (string) $stream->headers->get('Content-Type'));
        $this->assertFalse($stream->headers->has('Accept-Ranges'));

        $conversations = $this->getJson('/api/conversations', $this->authHeaders($ownerToken));
        $conversations->assertOk()
            ->assertJsonPath('conversations.0.latest_message.type', 'voice')
            ->assertJsonPath('conversations.0.latest_message.audio_duration_ms', 4200);
    }

    public function test_voice_upload_validates_mime_type_and_duration(): void
    {
        Storage::fake('local');

        $owner = User::factory()->create();
        $token = $owner->createToken('owner')->plainTextToken;

        $groupRes = $this->postJson('/api/family-groups', [
            'name' => 'Validation Family',
        ], $this->authHeaders($token));
        $conversationId = $groupRes->json('family_group.conversation_id');

        $badFile = UploadedFile::fake()->create('notes.txt', 10, 'text/plain');
        $this->post("/api/conversations/$conversationId/voice-messages", [
            'audio' => $badFile,
            'duration_ms' => 3000,
        ], array_merge($this->authHeaders($token), ['Accept' => 'application/json']))
            ->assertUnprocessable();

        $tooShort = UploadedFile::fake()->create('clip.webm', 10, 'audio/webm');
        $this->post("/api/conversations/$conversationId/voice-messages", [
            'audio' => $tooShort,
            'duration_ms' => 100,
        ], array_merge($this->authHeaders($token), ['Accept' => 'application/json']))
            ->assertUnprocessable();
    }

    public function test_non_members_cannot_upload_or_retrieve_voice_messages(): void
    {
        Queue::fake();
        Storage::fake('local');

        $owner = User::factory()->create();
        $outsider = User::factory()->create();

        $ownerToken = $owner->createToken('owner')->plainTextToken;
        $outsiderToken = $outsider->createToken('outsider')->plainTextToken;

        $groupRes = $this->postJson('/api/family-groups', [
            'name' => 'Private Voice Group',
        ], $this->authHeaders($ownerToken));
        $conversationId = $groupRes->json('family_group.conversation_id');

        $clip = UploadedFile::fake()->create('hello.webm', 16, 'audio/webm');
        $upload = $this->post("/api/conversations/$conversationId/voice-messages", [
            'audio' => $clip,
            'duration_ms' => 2500,
        ], $this->authHeaders($ownerToken))->assertCreated();

        $messageId = $upload->json('message.id');

        $this->post("/api/conversations/$conversationId/voice-messages", [
            'audio' => UploadedFile::fake()->create('intrude.webm', 16, 'audio/webm'),
            'duration_ms' => 2500,
        ], array_merge($this->authHeaders($outsiderToken), ['Accept' => 'application/json']))
            ->assertForbidden();

        $this->get("/api/messages/$messageId/audio", $this->authHeaders($outsiderToken))
            ->assertForbidden();
    }
}
