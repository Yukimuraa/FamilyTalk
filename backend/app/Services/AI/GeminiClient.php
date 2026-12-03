<?php

namespace App\Services\AI;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;

class GeminiClient
{
    /**
     * Send a structured JSON prompt to Gemini and return decoded JSON + usage metadata.
     *
     * @param  array<string, mixed>  $responseSchema
     * @return array{data: array<string, mixed>, model: string, promptTokens: int, outputTokens: int}
     */
    public function generateStructuredJson(
        string $prompt,
        array $responseSchema,
        float $temperature = 0.2,
        int $timeoutSeconds = 30,
    ): array {
        $apiKey = trim((string) config('services.gemini.api_key', ''));
        if ($apiKey === '') {
            throw new ConversationAssistantException(
                'Gemini API key is not configured on the server.',
                503,
            );
        }

        $model = (string) config('services.gemini.model', 'gemini-3.5-flash-lite');
        $baseUrl = rtrim(
            (string) config('services.gemini.base_url', 'https://generativelanguage.googleapis.com/v1beta'),
            '/',
        );
        $endpoint = "$baseUrl/models/$model:generateContent";

        try {
            $response = Http::timeout($timeoutSeconds)
                ->withHeaders([
                    'x-goog-api-key' => $apiKey,
                    'Content-Type' => 'application/json',
                ])
                ->post($endpoint, [
                    'contents' => [
                        [
                            'parts' => [
                                ['text' => $prompt],
                            ],
                        ],
                    ],
                    'generationConfig' => [
                        'temperature' => $temperature,
                        'responseMimeType' => 'application/json',
                        'responseSchema' => $responseSchema,
                    ],
                ]);
        } catch (ConnectionException $e) {
            $isTimeout = str_contains(strtolower($e->getMessage()), 'timed out')
                || str_contains(strtolower($e->getMessage()), 'timeout');

            throw new ConversationAssistantException(
                $isTimeout
                    ? 'AI assistant request timed out. Please try again.'
                    : 'Could not connect to AI assistant provider.',
                $isTimeout ? 504 : 503,
            );
        }

        if (! $response->successful()) {
            $status = $response->status();
            $providerMsg = (string) ($response->json('error.message') ?? '');

            if ($status === 429) {
                throw new ConversationAssistantException(
                    'AI assistant quota or rate limit reached. Please try again shortly.',
                    429,
                );
            }

            if ($status === 401 || $status === 403) {
                throw new ConversationAssistantException(
                    'AI assistant provider credentials are invalid or unauthorized.',
                    502,
                );
            }

            if ($status >= 500) {
                throw new ConversationAssistantException(
                    'AI assistant provider is temporarily unavailable. Please try again.',
                    503,
                );
            }

            $detail = $providerMsg !== '' ? $providerMsg : "HTTP $status";
            throw new ConversationAssistantException(
                "AI assistant request failed ($detail).",
                502,
            );
        }

        $payload = $response->json();
        $rawText = is_array($payload)
            ? ($payload['candidates'][0]['content']['parts'][0]['text'] ?? null)
            : null;

        if (! is_string($rawText) || trim($rawText) === '') {
            throw new ConversationAssistantException(
                'AI assistant returned an empty response.',
                502,
            );
        }

        $decoded = json_decode($rawText, true);
        if (! is_array($decoded)) {
            throw new ConversationAssistantException(
                'AI assistant returned malformed JSON.',
                502,
            );
        }

        return [
            'data' => $decoded,
            'model' => $model,
            'promptTokens' => (int) ($payload['usageMetadata']['promptTokenCount'] ?? 0),
            'outputTokens' => (int) ($payload['usageMetadata']['candidatesTokenCount'] ?? 0),
        ];
    }
}
