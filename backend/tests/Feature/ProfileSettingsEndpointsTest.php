<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class ProfileSettingsEndpointsTest extends TestCase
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

    public function test_update_profile_name_validates_and_persists(): void
    {
        $user = User::factory()->create(['name' => 'Original Name']);
        $token = $user->createToken('test')->plainTextToken;

        $this->withHeaders($this->authHeaders($token))
            ->patchJson('/api/user/profile', ['name' => '   '])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['name']);

        $response = $this->withHeaders($this->authHeaders($token))
            ->patchJson('/api/user/profile', ['name' => '  Maria Clara  '])
            ->assertOk()
            ->assertJsonPath('user.name', 'Maria Clara');

        $this->assertSame('Maria Clara', $user->fresh()->name);
        $this->assertSame($user->email, $response->json('user.email'));
    }

    public function test_avatar_upload_stream_permissions_and_delete(): void
    {
        Storage::fake('local');

        $owner = User::factory()->create();
        $groupMate = User::factory()->create();
        $stranger = User::factory()->create();

        $ownerToken = $owner->createToken('owner')->plainTextToken;
        $mateToken = $groupMate->createToken('mate')->plainTextToken;
        $strangerToken = $stranger->createToken('stranger')->plainTextToken;

        $group = $this->withHeaders($this->authHeaders($ownerToken))
            ->postJson('/api/family-groups', ['name' => 'Family'])
            ->assertCreated()
            ->json('family_group');

        $this->withHeaders($this->authHeaders($mateToken))
            ->postJson('/api/family-groups/join', ['invitation_code' => $group['invitation_code']])
            ->assertOk();

        // Reject unsupported file type
        $badFile = UploadedFile::fake()->create('notes.txt', 10, 'text/plain');
        $this->withHeaders($this->authHeaders($ownerToken))
            ->post('/api/user/avatar', ['avatar' => $badFile])
            ->assertStatus(422);

        // Upload valid PNG (1x1 transparent PNG bytes, no GD extension needed)
        $pngBytes = base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=');
        $png = UploadedFile::fake()->createWithContent('avatar.png', $pngBytes);
        $uploadResponse = $this->withHeaders($this->authHeaders($ownerToken))
            ->post('/api/user/avatar', ['avatar' => $png])
            ->assertOk()
            ->assertJsonPath('user.avatar_url', "/users/{$owner->id}/avatar");

        $firstPath = $owner->fresh()->avatar_path;
        $this->assertNotNull($firstPath);
        Storage::disk('local')->assertExists($firstPath);

        // Owner and group mate can stream; stranger gets 403
        $this->withHeaders($this->authHeaders($ownerToken))
            ->get("/api/users/{$owner->id}/avatar")
            ->assertOk();

        $this->withHeaders($this->authHeaders($mateToken))
            ->get("/api/users/{$owner->id}/avatar")
            ->assertOk();

        $this->withHeaders($this->authHeaders($strangerToken))
            ->get("/api/users/{$owner->id}/avatar")
            ->assertStatus(403);

        // Delete avatar
        $this->withHeaders($this->authHeaders($ownerToken))
            ->deleteJson('/api/user/avatar')
            ->assertOk()
            ->assertJsonPath('user.avatar_url', null);

        $this->assertNull($owner->fresh()->avatar_path);
        Storage::disk('local')->assertMissing($firstPath);

        $this->withHeaders($this->authHeaders($ownerToken))
            ->get("/api/users/{$owner->id}/avatar")
            ->assertNotFound();
    }

    public function test_email_change_requires_password_and_code_verification(): void
    {
        Mail::fake();

        $user = User::factory()->create([
            'email' => 'old@example.com',
            'password' => Hash::make('secret-password'),
        ]);
        $token = $user->createToken('test')->plainTextToken;

        // Wrong password rejected; email unchanged
        $this->withHeaders($this->authHeaders($token))
            ->postJson('/api/user/email-change', [
                'email' => 'new@example.com',
                'current_password' => 'wrong-password',
            ])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['current_password']);

        $this->assertSame('old@example.com', $user->fresh()->email);

        // Valid request stores pending_email without changing email yet
        $this->withHeaders($this->authHeaders($token))
            ->postJson('/api/user/email-change', [
                'email' => 'New@Example.com',
                'current_password' => 'secret-password',
            ])
            ->assertOk()
            ->assertJsonPath('user.email', 'old@example.com')
            ->assertJsonPath('user.pending_email', 'new@example.com');

        $this->assertSame('old@example.com', $user->fresh()->email);
        $this->assertSame('new@example.com', $user->fresh()->pending_email);

        // Wrong code fails
        $this->withHeaders($this->authHeaders($token))
            ->postJson('/api/user/email-change/verify', ['code' => '000000'])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['code']);

        // Set deterministic code hash & check expiry
        $user->forceFill([
            'pending_email_token_hash' => Hash::make('123456'),
            'pending_email_expires_at' => now()->subMinute(),
        ])->save();

        $this->withHeaders($this->authHeaders($token))
            ->postJson('/api/user/email-change/verify', ['code' => '123456'])
            ->assertStatus(422);

        // Valid unexpired code completes email change
        $user->forceFill([
            'pending_email_expires_at' => now()->addMinutes(10),
        ])->save();

        $this->withHeaders($this->authHeaders($token))
            ->postJson('/api/user/email-change/verify', ['code' => '123456'])
            ->assertOk()
            ->assertJsonPath('user.email', 'new@example.com')
            ->assertJsonPath('user.pending_email', null);

        $fresh = $user->fresh();
        $this->assertSame('new@example.com', $fresh->email);
        $this->assertNull($fresh->pending_email);
        $this->assertNull($fresh->pending_email_token_hash);
        $this->assertNull($fresh->pending_email_expires_at);
    }

    public function test_logout_revokes_sanctum_token_and_rejects_subsequent_requests(): void
    {
        $user = User::factory()->create();
        $token = $user->createToken('mobile_app')->plainTextToken;

        $this->withHeaders($this->authHeaders($token))
            ->getJson('/api/user')
            ->assertOk()
            ->assertJsonPath('user.id', $user->id);

        $this->withHeaders($this->authHeaders($token))
            ->postJson('/api/logout')
            ->assertOk();

        $this->assertDatabaseCount('personal_access_tokens', 0);

        $this->withHeaders($this->authHeaders($token))
            ->getJson('/api/user')
            ->assertStatus(401);

        $this->withHeaders($this->authHeaders($token))
            ->postJson('/api/logout')
            ->assertStatus(401);
    }
}
