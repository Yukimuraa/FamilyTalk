<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ApiPhaseOneTest extends TestCase
{
    use RefreshDatabase;

    public function test_health_endpoint_returns_ok(): void
    {
        $response = $this->getJson('/api/health');

        $response->assertOk()
            ->assertJsonStructure([
                'status',
                'service',
                'version',
                'database',
                'timestamp',
            ])
            ->assertJson([
                'status' => 'ok',
                'service' => 'familytalk-api',
            ]);
    }

    public function test_user_can_register_and_requires_email_verification(): void
    {
        $response = $this->postJson('/api/register', [
            'name' => 'Maria Santos',
            'email' => 'maria@example.com',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'preferred_language' => 'hil',
        ]);

        $response->assertCreated()
            ->assertJsonStructure([
                'message',
                'email_verification_required',
                'user' => ['id', 'name', 'email', 'email_verified', 'preferred_language'],
            ])
            ->assertJsonPath('email_verification_required', true)
            ->assertJsonPath('user.email_verified', false)
            ->assertJsonPath('user.preferred_language', 'hil');

        $this->assertArrayNotHasKey('token', $response->json());

        $this->assertDatabaseHas('users', [
            'email' => 'maria@example.com',
            'preferred_language' => 'hil',
        ]);
    }

    public function test_user_can_login_and_rejects_invalid_credentials(): void
    {
        User::factory()->create([
            'email' => 'juan@example.com',
            'password' => 'secret1234',
            'preferred_language' => 'fil',
        ]);

        $invalid = $this->postJson('/api/login', [
            'email' => 'juan@example.com',
            'password' => 'wrong-password',
        ]);
        $invalid->assertUnauthorized();

        $valid = $this->postJson('/api/login', [
            'email' => 'juan@example.com',
            'password' => 'secret1234',
        ]);

        $valid->assertOk()
            ->assertJsonStructure(['token', 'user'])
            ->assertJsonPath('user.preferred_language', 'fil');
    }

    public function test_authenticated_user_can_update_preferred_language_and_logout(): void
    {
        $user = User::factory()->create([
            'preferred_language' => 'en',
        ]);

        $token = $user->createToken('test_device')->plainTextToken;

        $this->patchJson('/api/user/language', [
            'preferred_language' => 'invalid_code',
        ], [
            'Authorization' => "Bearer $token",
        ])->assertUnprocessable();

        $update = $this->patchJson('/api/user/language', [
            'preferred_language' => 'fil',
        ], [
            'Authorization' => "Bearer $token",
        ]);

        $update->assertOk()
            ->assertJsonPath('user.preferred_language', 'fil');

        $this->postJson('/api/logout', [], [
            'Authorization' => "Bearer $token",
        ])->assertOk();
    }
}
