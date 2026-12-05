<?php

namespace Tests\Feature;

use App\Models\User;
use App\Notifications\ResetPasswordNotification;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Password;
use Tests\TestCase;

class PasswordRecoveryTest extends TestCase
{
    use RefreshDatabase;

    public function test_forgot_password_returns_neutral_response_and_sends_notification_only_for_existing_users(): void
    {
        Notification::fake();
        config(['auth.passwords.users.reset_url' => 'https://familytalk.app/reset-password']);

        $user = User::factory()->create([
            'email' => 'maria@example.com',
            'password' => Hash::make('old-password-123'),
        ]);

        // Existing account
        $existingResponse = $this->postJson('/api/forgot-password', [
            'email' => 'Maria@Example.com',
        ])
            ->assertOk()
            ->assertJson([
                'message' => 'If an account exists for this email address, a password reset link will be sent.',
            ]);

        // Unknown email returns identical neutral response
        $unknownResponse = $this->postJson('/api/forgot-password', [
            'email' => 'unknown@example.com',
        ])
            ->assertOk()
            ->assertJson([
                'message' => 'If an account exists for this email address, a password reset link will be sent.',
            ]);

        $this->assertSame($existingResponse->json(), $unknownResponse->json());

        Notification::assertSentTo($user, ResetPasswordNotification::class, function ($notification) use ($user) {
            $mail = $notification->toMail($user);
            $this->assertSame('Reset your FamilyTalk password', $mail->subject);
            $this->assertStringContainsString('https://familytalk.app/reset-password', $mail->actionUrl);
            $this->assertStringContainsString('token=', $mail->actionUrl);
            $this->assertStringContainsString('email=maria%40example.com', $mail->actionUrl);

            $bodyText = implode(' ', array_merge($mail->introLines, $mail->outroLines));
            $this->assertStringContainsString('60 minutes', $bodyText);
            $this->assertStringContainsString('ignore', $bodyText);
            $this->assertStringNotContainsString('old-password-123', $bodyText);

            return true;
        });

        Notification::assertCount(1);

        // Token stored hashed in password_reset_tokens
        $record = DB::table('password_reset_tokens')->where('email', 'maria@example.com')->first();
        $this->assertNotNull($record);
    }

    public function test_forgot_password_validates_email_format(): void
    {
        $this->postJson('/api/forgot-password', [
            'email' => 'not-an-email',
        ])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['email']);
    }

    public function test_reset_password_updates_password_revokes_only_target_users_sanctum_tokens_and_prevents_reuse(): void
    {
        $user = User::factory()->create([
            'email' => 'maria@example.com',
            'password' => Hash::make('old-password-123'),
        ]);
        $otherUser = User::factory()->create([
            'email' => 'other@example.com',
            'password' => Hash::make('other-password-123'),
        ]);

        $userToken = $user->createToken('phone')->plainTextToken;
        $otherToken = $otherUser->createToken('tablet')->plainTextToken;

        $resetToken = Password::broker()->createToken($user);

        // Confirmation mismatch rejected
        $this->postJson('/api/reset-password', [
            'email' => 'maria@example.com',
            'token' => $resetToken,
            'password' => 'new-password-456',
            'password_confirmation' => 'different-password',
        ])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['password']);

        // Weak password rejected
        $this->postJson('/api/reset-password', [
            'email' => 'maria@example.com',
            'token' => $resetToken,
            'password' => 'short',
            'password_confirmation' => 'short',
        ])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['password']);

        // Invalid token rejected
        $this->postJson('/api/reset-password', [
            'email' => 'maria@example.com',
            'token' => 'invalid-reset-token',
            'password' => 'new-password-456',
            'password_confirmation' => 'new-password-456',
        ])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['token']);

        // Valid reset succeeds
        $this->postJson('/api/reset-password', [
            'email' => 'maria@example.com',
            'token' => $resetToken,
            'password' => 'new-password-456',
            'password_confirmation' => 'new-password-456',
        ])
            ->assertOk();

        // Password updated & hashed
        $this->assertTrue(Hash::check('new-password-456', $user->fresh()->password));
        $this->assertFalse(Hash::check('old-password-123', $user->fresh()->password));

        // Token cannot be reused
        $this->postJson('/api/reset-password', [
            'email' => 'maria@example.com',
            'token' => $resetToken,
            'password' => 'another-password-789',
            'password_confirmation' => 'another-password-789',
        ])
            ->assertStatus(422);

        // User's existing Sanctum token is revoked; other user's token still works
        $this->app['auth']->forgetGuards();
        $this->withHeaders(['Authorization' => "Bearer {$userToken}"])
            ->getJson('/api/user')
            ->assertStatus(401);

        $this->app['auth']->forgetGuards();
        $this->withHeaders(['Authorization' => "Bearer {$otherToken}"])
            ->getJson('/api/user')
            ->assertOk()
            ->assertJsonPath('user.id', $otherUser->id);

        // Login works with new password and fails with old password
        $this->postJson('/api/login', [
            'email' => 'maria@example.com',
            'password' => 'old-password-123',
        ])->assertStatus(401);

        $this->postJson('/api/login', [
            'email' => 'maria@example.com',
            'password' => 'new-password-456',
        ])->assertOk();
    }

    public function test_expired_reset_token_is_rejected(): void
    {
        $user = User::factory()->create([
            'email' => 'expired@example.com',
            'password' => Hash::make('old-password-123'),
        ]);

        $resetToken = Password::broker()->createToken($user);

        DB::table('password_reset_tokens')
            ->where('email', 'expired@example.com')
            ->update(['created_at' => now()->subMinutes(61)]);

        $this->postJson('/api/reset-password', [
            'email' => 'expired@example.com',
            'token' => $resetToken,
            'password' => 'new-password-456',
            'password_confirmation' => 'new-password-456',
        ])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['token']);
    }

    public function test_forgot_and_reset_password_endpoints_are_rate_limited(): void
    {
        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/forgot-password', [
                'email' => 'ratelimit@example.com',
            ])->assertOk();
        }

        $this->postJson('/api/forgot-password', [
            'email' => 'ratelimit@example.com',
        ])->assertStatus(429);

        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/reset-password', [
                'email' => 'ratelimit@example.com',
                'token' => 'bad-token',
                'password' => 'new-password-456',
                'password_confirmation' => 'new-password-456',
            ])->assertStatus(422);
        }

        $this->postJson('/api/reset-password', [
            'email' => 'ratelimit@example.com',
            'token' => 'bad-token',
            'password' => 'new-password-456',
            'password_confirmation' => 'new-password-456',
        ])->assertStatus(429);
    }
}
