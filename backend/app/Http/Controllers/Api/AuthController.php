<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Models\UserBlock;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Password;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\URL;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Symfony\Component\HttpFoundation\StreamedResponse;

class AuthController extends Controller
{
    /**
     * @var array<string, array{ext: string, mime: string}>
     */
    private const ALLOWED_AVATAR_MIMES = [
        'image/jpeg' => ['ext' => 'jpg', 'mime' => 'image/jpeg'],
        'image/jpg' => ['ext' => 'jpg', 'mime' => 'image/jpeg'],
        'image/png' => ['ext' => 'png', 'mime' => 'image/png'],
        'image/webp' => ['ext' => 'webp', 'mime' => 'image/webp'],
    ];
    public function register(Request $request): JsonResponse
    {
        $request->merge([
            'email' => strtolower(trim((string) $request->input('email', ''))),
        ]);

        $validated = $request->validate([
            'name' => ['required', 'string', 'max:255'],
            'email' => ['required', 'string', 'email', 'max:255', 'unique:users,email'],
            'password' => ['required', 'string', 'min:8', 'confirmed'],
            'preferred_language' => ['sometimes', 'string', Rule::in(['en', 'fil', 'hil'])],
            'device_name' => ['sometimes', 'string', 'max:100'],
        ], [
            'email.unique' => 'This email address is already registered. Please log in instead.',
        ]);

        try {
            $user = User::create([
                'name' => trim($validated['name']),
                'email' => $validated['email'],
                'password' => $validated['password'],
                'preferred_language' => $validated['preferred_language'] ?? 'en',
            ]);
        } catch (QueryException) {
            return response()->json([
                'message' => 'This email address is already registered. Please log in instead.',
                'errors' => [
                    'email' => ['This email address is already registered. Please log in instead.'],
                ],
            ], 422);
        }

        $user->sendEmailVerificationNotification();

        return response()->json([
            'message' => 'Verification email sent. Please verify your email address before logging in.',
            'email_verification_required' => true,
            'user' => $this->formatUser($user),
        ], 201);
    }

    public function login(Request $request): JsonResponse
    {
        $normalizedEmail = strtolower(trim((string) $request->input('email', '')));
        $request->merge(['email' => $normalizedEmail]);

        $validated = $request->validate([
            'email' => ['required', 'string', 'email'],
            'password' => ['required', 'string'],
            'device_name' => ['sometimes', 'string', 'max:100'],
        ]);

        $user = User::where('email', $validated['email'])->first();

        if (! $user || ! Hash::check($validated['password'], $user->password)) {
            return response()->json([
                'message' => 'Invalid email or password.',
            ], 401);
        }

        if (! $user->hasVerifiedEmail()) {
            return response()->json([
                'message' => 'Please verify your email address before logging in.',
                'code' => 'email_not_verified',
                'email_verification_required' => true,
            ], 403);
        }

        $token = $user->createToken($validated['device_name'] ?? 'mobile_app')->plainTextToken;

        return response()->json([
            'token' => $token,
            'user' => $this->formatUser($user),
        ]);
    }

    public function verifyEmail(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'id' => ['required', 'integer'],
            'hash' => ['required', 'string'],
            'expires' => ['required', 'integer'],
            'signature' => ['required', 'string'],
        ]);

        $signedPath = route('verification.verify.signed', [
            'id' => $validated['id'],
            'hash' => $validated['hash'],
        ], false).'?expires='.$validated['expires'].'&signature='.$validated['signature'];

        $signedRequest = Request::create($signedPath, 'GET');
        if (! URL::hasValidSignature($signedRequest, absolute: false)) {
            $isExpired = (int) $validated['expires'] < now()->getTimestamp();
            $message = $isExpired
                ? 'This verification link has expired. Please request a new verification email.'
                : 'This verification link is invalid.';

            return response()->json([
                'message' => $message,
                'errors' => ['signature' => [$message]],
            ], 422);
        }

        $user = User::find((int) $validated['id']);
        if (! $user || ! hash_equals(sha1($user->getEmailForVerification()), $validated['hash'])) {
            return response()->json([
                'message' => 'This verification link is invalid.',
                'errors' => ['hash' => ['This verification link is invalid.']],
            ], 422);
        }

        if ($user->hasVerifiedEmail()) {
            return response()->json([
                'message' => 'This verification link has already been used. Please log in.',
                'errors' => ['signature' => ['This verification link has already been used. Please log in.']],
            ], 422);
        }

        $user->markEmailAsVerified();

        return response()->json([
            'message' => 'Your email address has been verified. You can now log in.',
        ]);
    }

    public function resendVerification(Request $request): JsonResponse
    {
        $request->merge([
            'email' => strtolower(trim((string) $request->input('email', ''))),
        ]);

        $validated = $request->validate([
            'email' => ['required', 'string', 'email', 'max:255'],
        ]);

        $user = User::where('email', $validated['email'])->first();
        if ($user && ! $user->hasVerifiedEmail()) {
            $cooldownKey = "verify_resend_cooldown:{$user->id}";
            if (! Cache::has($cooldownKey)) {
                $user->sendEmailVerificationNotification();
                Cache::put($cooldownKey, true, now()->addSeconds(60));
            }
        }

        return response()->json([
            'message' => 'If an unverified account exists for this email address, a verification email has been sent.',
        ]);
    }

    public function verificationStatus(Request $request): JsonResponse
    {
        $request->merge([
            'email' => strtolower(trim((string) $request->input('email', ''))),
        ]);

        $validated = $request->validate([
            'email' => ['required', 'string', 'email', 'max:255'],
        ]);

        $user = User::where('email', $validated['email'])->first();

        return response()->json([
            'verified' => $user !== null && $user->hasVerifiedEmail(),
        ]);
    }

    public function forgotPassword(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'email' => ['required', 'string', 'email', 'max:255'],
        ]);

        $email = strtolower(trim($validated['email']));
        Password::broker()->sendResetLink(['email' => $email]);

        return response()->json([
            'message' => 'If an account exists for this email address, a password reset link will be sent.',
        ]);
    }

    public function resetPassword(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'email' => ['required', 'string', 'email', 'max:255'],
            'token' => ['required', 'string'],
            'password' => ['required', 'string', 'min:8', 'confirmed'],
        ]);

        $status = Password::broker()->reset(
            [
                'email' => strtolower(trim($validated['email'])),
                'token' => $validated['token'],
                'password' => $validated['password'],
                'password_confirmation' => $request->input('password_confirmation'),
            ],
            function (User $user, string $password): void {
                $user->forceFill([
                    'password' => $password,
                    'remember_token' => Str::random(60),
                ])->save();

                // Revoke all Sanctum tokens belonging to this user only.
                $user->tokens()->delete();
            }
        );

        if ($status === Password::PASSWORD_RESET) {
            return response()->json([
                'message' => 'Your password has been reset. Please sign in with your new password.',
            ]);
        }

        $errorMessage = __($status);
        $errorKey = $status === Password::INVALID_USER ? 'email' : 'token';

        return response()->json([
            'message' => $errorMessage,
            'errors' => [
                $errorKey => [$errorMessage],
            ],
        ], 422);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()?->currentAccessToken()?->delete();

        return response()->json([
            'message' => 'Signed out successfully.',
        ]);
    }

    public function user(Request $request): JsonResponse
    {
        return response()->json([
            'user' => $this->formatUser($request->user()),
        ]);
    }

    public function updateProfile(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'name' => ['required', 'string', 'min:2', 'max:255'],
        ]);

        $name = trim($validated['name']);
        if (mb_strlen($name) < 2) {
            return response()->json([
                'message' => 'Display name must be at least 2 characters.',
                'errors' => ['name' => ['Display name must be at least 2 characters.']],
            ], 422);
        }

        $user = $request->user();
        $user->update(['name' => $name]);

        return response()->json([
            'user' => $this->formatUser($user->fresh()),
        ]);
    }

    public function uploadAvatar(Request $request): JsonResponse
    {
        $request->validate([
            'avatar' => ['required', 'file', 'max:5120'],
        ], [
            'avatar.required' => 'Please select a profile photo to upload.',
            'avatar.file' => 'Invalid profile photo upload.',
            'avatar.max' => 'Profile photo must be 5 MB or smaller.',
        ]);

        $file = $request->file('avatar');
        if ($file === null || ! $file->isValid()) {
            return response()->json([
                'message' => 'Profile photo upload failed before reaching the server. Please try again.',
                'errors' => ['avatar' => ['Upload failed.']],
            ], 422);
        }

        $detectedMime = strtolower(trim((string) $file->getMimeType()));
        $resolved = self::ALLOWED_AVATAR_MIMES[$detectedMime] ?? null;

        if ($resolved === null) {
            return response()->json([
                'message' => 'Unsupported image format. Please upload a JPG, PNG, or WebP photo.',
                'errors' => ['avatar' => ['Unsupported image format.']],
            ], 422);
        }

        $user = $request->user();
        $directory = "avatars/{$user->id}";
        $filename = Str::uuid()->toString().'.'.$resolved['ext'];
        $storedPath = Storage::disk('local')->putFileAs($directory, $file, $filename);

        if ($storedPath === false) {
            return response()->json([
                'message' => 'Unable to store profile photo on the server. Please try again.',
            ], 500);
        }

        $oldPath = $user->avatar_path;
        $user->update(['avatar_path' => $storedPath]);

        if ($oldPath && $oldPath !== $storedPath) {
            Storage::disk('local')->delete($oldPath);
        }

        return response()->json([
            'user' => $this->formatUser($user->fresh()),
        ]);
    }

    public function deleteAvatar(Request $request): JsonResponse
    {
        $user = $request->user();
        $oldPath = $user->avatar_path;
        $user->update(['avatar_path' => null]);

        if ($oldPath) {
            Storage::disk('local')->delete($oldPath);
        }

        return response()->json([
            'user' => $this->formatUser($user->fresh()),
        ]);
    }

    public function streamAvatar(Request $request, User $user): StreamedResponse|JsonResponse
    {
        $viewer = $request->user();
        if ($viewer->id !== $user->id) {
            if (UserBlock::isBlockedBetween($viewer->id, $user->id)) {
                return response()->json(['message' => 'Forbidden.'], 403);
            }

            $sharesGroup = DB::table('family_group_members as m1')
                ->join('family_group_members as m2', 'm1.family_group_id', '=', 'm2.family_group_id')
                ->where('m1.user_id', $viewer->id)
                ->where('m2.user_id', $user->id)
                ->exists();

            $hasFriendRelation = DB::table('friend_requests')
                ->whereIn('status', ['pending', 'accepted'])
                ->where(function ($q) use ($viewer, $user) {
                    $q->where(function ($sub) use ($viewer, $user) {
                        $sub->where('sender_id', $viewer->id)
                            ->where('receiver_id', $user->id);
                    })->orWhere(function ($sub) use ($viewer, $user) {
                        $sub->where('sender_id', $user->id)
                            ->where('receiver_id', $viewer->id);
                    });
                })
                ->exists();

            if (! $sharesGroup && ! $hasFriendRelation) {
                return response()->json(['message' => 'Forbidden.'], 403);
            }
        }

        $disk = Storage::disk('local');
        if (! $user->avatar_path || ! $disk->exists($user->avatar_path)) {
            return response()->json(['message' => 'Profile photo not found.'], 404);
        }

        $fullPath = $disk->path($user->avatar_path);
        $ext = strtolower(pathinfo($user->avatar_path, PATHINFO_EXTENSION));
        $mimeType = match ($ext) {
            'png' => 'image/png',
            'webp' => 'image/webp',
            default => 'image/jpeg',
        };
        $size = filesize($fullPath);

        return response()->stream(function () use ($fullPath) {
            $stream = fopen($fullPath, 'rb');
            if ($stream !== false) {
                fpassthru($stream);
                fclose($stream);
            }
        }, 200, [
            'Content-Type' => $mimeType,
            'Content-Length' => $size !== false ? (string) $size : '0',
            'Cache-Control' => 'private, max-age=300',
        ]);
    }

    public function requestEmailChange(Request $request): JsonResponse
    {
        $user = $request->user();

        $validated = $request->validate([
            'email' => ['required', 'string', 'email', 'max:255', Rule::unique('users', 'email')->ignore($user->id)],
            'current_password' => ['required', 'string'],
        ]);

        if (! Hash::check($validated['current_password'], $user->password)) {
            return response()->json([
                'message' => 'Current password is incorrect.',
                'errors' => ['current_password' => ['Current password is incorrect.']],
            ], 422);
        }

        $newEmail = strtolower(trim($validated['email']));
        if ($newEmail === strtolower($user->email)) {
            return response()->json([
                'message' => 'Please enter a different email address.',
                'errors' => ['email' => ['Please enter a different email address.']],
            ], 422);
        }

        $code = str_pad((string) random_int(0, 999999), 6, '0', STR_PAD_LEFT);

        $user->update([
            'pending_email' => $newEmail,
            'pending_email_token_hash' => Hash::make($code),
            'pending_email_expires_at' => now()->addMinutes(15),
        ]);

        Mail::raw(
            "Your FamilyTalk email verification code is: {$code}\n\nThis code expires in 15 minutes.",
            function ($message) use ($newEmail) {
                $message->to($newEmail)
                    ->subject('FamilyTalk Email Verification Code');
            }
        );

        return response()->json([
            'message' => 'Verification code sent to your new email address.',
            'user' => $this->formatUser($user->fresh()),
        ]);
    }

    public function verifyEmailChange(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'code' => ['required', 'string', 'size:6'],
        ]);

        $user = $request->user();

        if (! $user->pending_email || ! $user->pending_email_token_hash || ! $user->pending_email_expires_at) {
            return response()->json([
                'message' => 'No pending email change request found.',
            ], 422);
        }

        if ($user->pending_email_expires_at->isPast()) {
            return response()->json([
                'message' => 'Verification code has expired. Please request a new code.',
            ], 422);
        }

        if (! Hash::check($validated['code'], $user->pending_email_token_hash)) {
            return response()->json([
                'message' => 'Invalid verification code.',
                'errors' => ['code' => ['Invalid verification code.']],
            ], 422);
        }

        $updated = DB::transaction(function () use ($user) {
            $locked = User::query()->whereKey($user->id)->lockForUpdate()->firstOrFail();
            $exists = User::query()
                ->where('email', $locked->pending_email)
                ->where('id', '!=', $locked->id)
                ->exists();

            if ($exists) {
                return false;
            }

            $locked->forceFill([
                'email' => $locked->pending_email,
                'email_verified_at' => now(),
                'pending_email' => null,
                'pending_email_token_hash' => null,
                'pending_email_expires_at' => null,
            ])->save();

            return true;
        });

        if (! $updated) {
            return response()->json([
                'message' => 'That email address is already in use.',
            ], 422);
        }

        return response()->json([
            'message' => 'Email address verified and updated.',
            'user' => $this->formatUser($user->fresh()),
        ]);
    }

    /**
     * @return array<string, mixed>
     */
    private function formatUser(User $user): array
    {
        return [
            'id' => $user->id,
            'name' => $user->name,
            'email' => $user->email,
            'email_verified' => $user->hasVerifiedEmail(),
            'preferred_language' => $user->preferred_language,
            'avatar_url' => $user->avatar_path ? "/users/{$user->id}/avatar" : null,
            'pending_email' => $user->pending_email,
            'show_active_status' => (bool) ($user->show_active_status ?? true),
        ];
    }
}
