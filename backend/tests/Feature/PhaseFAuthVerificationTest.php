<?php

namespace Tests\Feature;

use App\Models\User;
use App\Notifications\VerifyEmailNotification;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class PhaseFAuthVerificationTest extends TestCase
{
    use RefreshDatabase;

    /**
     * @return array{id: string, hash: string, expires: string, signature: string}
     */
    private function extractVerificationParams(VerifyEmailNotification $notification, User $user): array
    {
        $mail = $notification->toMail($user);
        $query = [];
        parse_str((string) parse_url($mail->actionUrl, PHP_URL_QUERY), $query);

        return [
            'id' => (string) ($query['id'] ?? ''),
            'hash' => (string) ($query['hash'] ?? ''),
            'expires' => (string) ($query['expires'] ?? ''),
            'signature' => (string) ($query['signature'] ?? ''),
        ];
    }

    public function test_registration_normalizes_email_rejects_case_insensitive_duplicates_and_sends_verification_email(): void
    {
        Notification::fake();

        $response = $this->postJson('/api/register', [
            'name' => '  Maria Santos  ',
            'email' => '  Maria.Santos@Example.COM  ',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'preferred_language' => 'en',
        ]);

        $response->assertCreated()
            ->assertJsonPath('email_verification_required', true)
            ->assertJsonPath('user.email', 'maria.santos@example.com')
            ->assertJsonPath('user.email_verified', false);

        $this->assertArrayNotHasKey('token', $response->json());

        $user = User::where('email', 'maria.santos@example.com')->firstOrFail();
        $this->assertNull($user->email_verified_at);

        Notification::assertSentTo($user, VerifyEmailNotification::class, function ($notification) use ($user) {
            $mail = $notification->toMail($user);
            $this->assertSame('Verify your FamilyTalk email address', $mail->subject);
            $this->assertStringContainsString('/verify-email', $mail->actionUrl);
            $params = $this->extractVerificationParams($notification, $user);
            $this->assertSame((string) $user->id, $params['id']);
            $this->assertSame(sha1($user->email), $params['hash']);
            $this->assertNotEmpty($params['expires']);
            $this->assertNotEmpty($params['signature']);
            return true;
        });

        // Exact duplicate rejected
        $this->postJson('/api/register', [
            'name' => 'Another Person',
            'email' => 'maria.santos@example.com',
            'password' => 'password123',
            'password_confirmation' => 'password123',
        ])
            ->assertStatus(422)
            ->assertJsonPath(
                'errors.email.0',
                'This email address is already registered. Please log in instead.'
            );

        // Case-insensitive duplicate rejected without revealing owner's name
        $dupResponse = $this->postJson('/api/register', [
            'name' => 'Another Person',
            'email' => 'MARIA.SANTOS@EXAMPLE.COM',
            'password' => 'password123',
            'password_confirmation' => 'password123',
        ])
            ->assertStatus(422)
            ->assertJsonPath(
                'errors.email.0',
                'This email address is already registered. Please log in instead.'
            );

        $this->assertStringNotContainsString('Maria Santos', $dupResponse->getContent());
        $this->assertSame(1, User::where('email', 'maria.santos@example.com')->count());
    }

    public function test_unverified_login_is_blocked_and_verified_login_succeeds_with_verification_link_lifecycle(): void
    {
        Notification::fake();

        $this->postJson('/api/register', [
            'name' => 'Juan Dela Cruz',
            'email' => 'juan@example.com',
            'password' => 'password123',
            'password_confirmation' => 'password123',
        ])->assertCreated();

        $user = User::where('email', 'juan@example.com')->firstOrFail();

        // Unverified login rejected with 403 and no token
        $unverifiedLogin = $this->postJson('/api/login', [
            'email' => 'JUAN@example.com',
            'password' => 'password123',
        ]);
        $unverifiedLogin->assertStatus(403)
            ->assertJsonPath('code', 'email_not_verified')
            ->assertJsonPath('email_verification_required', true)
            ->assertJsonPath('message', 'Please verify your email address before logging in.');
        $this->assertArrayNotHasKey('token', $unverifiedLogin->json());

        // Invalid credentials still return 401
        $this->postJson('/api/login', [
            'email' => 'juan@example.com',
            'password' => 'wrong-password',
        ])->assertStatus(401);

        // Verification status is false before verifying
        $this->postJson('/api/email/verification-status', [
            'email' => 'juan@example.com',
        ])->assertOk()->assertJsonPath('verified', false);

        $params = null;
        Notification::assertSentTo($user, VerifyEmailNotification::class, function ($notification) use ($user, &$params) {
            $params = $this->extractVerificationParams($notification, $user);
            return true;
        });
        $this->assertNotNull($params);

        // Invalid signature rejected
        $this->postJson('/api/email/verify', [
            ...$params,
            'signature' => 'tampered-signature',
        ])->assertStatus(422);

        // Expired link rejected
        $this->travel(61)->minutes();
        $this->postJson('/api/email/verify', $params)
            ->assertStatus(422);
        $this->travelBack();

        // Valid verification succeeds
        $this->postJson('/api/email/verify', $params)
            ->assertOk();

        $this->assertNotNull($user->fresh()->email_verified_at);

        // Reused link rejected
        $this->postJson('/api/email/verify', $params)
            ->assertStatus(422);

        // Status is now verified
        $this->postJson('/api/email/verification-status', [
            'email' => 'juan@example.com',
        ])->assertOk()->assertJsonPath('verified', true);

        // Verified login succeeds and issues token
        $loginResponse = $this->postJson('/api/login', [
            'email' => 'juan@example.com',
            'password' => 'password123',
        ])->assertOk();

        $token = (string) $loginResponse->json('token');
        $this->assertNotEmpty($token);

        // Logout revokes token, and user can log in again cleanly
        $this->withHeaders(['Authorization' => "Bearer {$token}"])
            ->postJson('/api/logout')
            ->assertOk();

        $this->app['auth']->forgetGuards();
        $this->withHeaders(['Authorization' => "Bearer {$token}"])
            ->getJson('/api/user')
            ->assertStatus(401);

        $secondLogin = $this->postJson('/api/login', [
            'email' => 'juan@example.com',
            'password' => 'password123',
        ])->assertOk();
        $secondToken = (string) $secondLogin->json('token');
        $this->assertNotEmpty($secondToken);
        $this->assertNotSame($token, $secondToken);

        $this->app['auth']->forgetGuards();
        $this->withHeaders(['Authorization' => "Bearer {$secondToken}"])
            ->getJson('/api/user')
            ->assertOk()
            ->assertJsonPath('user.id', $user->id);
    }

    public function test_resend_verification_respects_cooldown_and_rate_limits_and_login_rate_limits(): void
    {
        Notification::fake();

        $user = User::factory()->unverified()->create([
            'email' => 'resend@example.com',
        ]);

        // Neutral response for unknown email
        $this->postJson('/api/email/verification-resend', [
            'email' => 'nobody@example.com',
        ])->assertOk();
        Notification::assertNothingSent();

        // First resend sends once; immediate second hits 60s cooldown
        $this->postJson('/api/email/verification-resend', [
            'email' => 'resend@example.com',
        ])->assertOk();
        $this->postJson('/api/email/verification-resend', [
            'email' => 'resend@example.com',
        ])->assertOk();
        Notification::assertSentToTimes($user, VerifyEmailNotification::class, 1);

        // Exceeding 3/min rate limit returns 429
        $this->postJson('/api/email/verification-resend', [
            'email' => 'resend@example.com',
        ])->assertOk();
        $this->postJson('/api/email/verification-resend', [
            'email' => 'resend@example.com',
        ])->assertStatus(429);

        // Login rate limit (5/min)
        $verified = User::factory()->create(['email' => 'ratelimit@example.com']);
        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/login', [
                'email' => $verified->email,
                'password' => 'wrong-password',
            ])->assertStatus(401);
        }
        $this->postJson('/api/login', [
            'email' => $verified->email,
            'password' => 'wrong-password',
        ])->assertStatus(429);
    }

    public function test_different_accounts_cannot_reuse_each_others_sessions(): void
    {
        $userA = User::factory()->create(['email' => 'a@example.com']);
        $userB = User::factory()->create(['email' => 'b@example.com']);

        $tokenA = $this->postJson('/api/login', [
            'email' => $userA->email,
            'password' => 'password',
        ])->assertOk()->json('token');

        $this->app['auth']->forgetGuards();
        $this->withHeaders(['Authorization' => "Bearer {$tokenA}"])
            ->getJson('/api/user')
            ->assertOk()
            ->assertJsonPath('user.id', $userA->id);

        $this->withHeaders(['Authorization' => "Bearer {$tokenA}"])
            ->postJson('/api/logout')
            ->assertOk();

        $tokenB = $this->postJson('/api/login', [
            'email' => $userB->email,
            'password' => 'password',
        ])->assertOk()->json('token');

        $this->app['auth']->forgetGuards();
        $this->withHeaders(['Authorization' => "Bearer {$tokenA}"])
            ->getJson('/api/user')
            ->assertStatus(401);

        $this->app['auth']->forgetGuards();
        $this->withHeaders(['Authorization' => "Bearer {$tokenB}"])
            ->getJson('/api/user')
            ->assertOk()
            ->assertJsonPath('user.id', $userB->id);
    }
}
