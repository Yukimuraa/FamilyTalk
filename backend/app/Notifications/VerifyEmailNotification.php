<?php

namespace App\Notifications;

use Illuminate\Bus\Queueable;
use Illuminate\Notifications\Messages\MailMessage;
use Illuminate\Notifications\Notification;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\URL;

class VerifyEmailNotification extends Notification
{
    use Queueable;

    /**
     * @return array<int, string>
     */
    public function via(object $notifiable): array
    {
        return ['mail'];
    }

    public function toMail(object $notifiable): MailMessage
    {
        $expireMinutes = (int) config('auth.verification.expire', 60);
        $hash = sha1($notifiable->getEmailForVerification());

        $signedPath = URL::temporarySignedRoute(
            'verification.verify.signed',
            Carbon::now()->addMinutes($expireMinutes),
            [
                'id' => $notifiable->getKey(),
                'hash' => $hash,
            ],
            absolute: false,
        );

        $parsedQuery = [];
        $queryString = (string) parse_url($signedPath, PHP_URL_QUERY);
        parse_str($queryString, $parsedQuery);

        $baseUrl = rtrim(
            (string) config('auth.verification.url', 'https://familytalk.app/verify-email'),
            '/?&',
        );
        $separator = str_contains($baseUrl, '?') ? '&' : '?';
        $verificationUrl = $baseUrl.$separator.http_build_query([
            'id' => $notifiable->getKey(),
            'hash' => $hash,
            'expires' => $parsedQuery['expires'] ?? '',
            'signature' => $parsedQuery['signature'] ?? '',
        ]);

        return (new MailMessage)
            ->subject('Verify your FamilyTalk email address')
            ->greeting('FamilyTalk')
            ->line('Thank you for creating a FamilyTalk account. Please verify your email address to activate account access.')
            ->action('Verify Email', $verificationUrl)
            ->line("This verification link will expire in {$expireMinutes} minutes.")
            ->line('If you did not create a FamilyTalk account, you can safely ignore this email.');
    }
}
