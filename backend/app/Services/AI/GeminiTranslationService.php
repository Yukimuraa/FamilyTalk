<?php

namespace App\Services\AI;

use App\Contracts\TranslationService;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;

class GeminiTranslationService implements TranslationService
{
    private const LANGUAGE_LABELS = [
        'en' => 'English',
        'fil' => 'Filipino / Tagalog',
        'hil' => 'Hiligaynon / Ilonggo',
        'mixed' => 'mixed (code-switched)',
        'unknown' => 'unknown',
    ];

    public function translate(
        string $text,
        ?string $sourceLanguage,
        string $targetLanguage,
    ): TranslationResult {
        $trimmed = trim($text);
        if ($trimmed === '') {
            throw new TranslationException('Cannot translate empty text.');
        }

        if (! in_array($targetLanguage, ['en', 'fil', 'hil'], true)) {
            throw new TranslationException("Unsupported target language: $targetLanguage");
        }

        $apiKey = trim((string) config('services.gemini.api_key', ''));
        if ($apiKey === '') {
            throw new TranslationException(
                'Gemini API key is not configured. Set GEMINI_API_KEY in backend/.env.'
            );
        }

        $model = (string) config('services.gemini.model', 'gemini-3.5-flash-lite');
        $baseUrl = rtrim((string) config('services.gemini.base_url', 'https://generativelanguage.googleapis.com/v1beta'), '/');
        $endpoint = "$baseUrl/models/$model:generateContent";

        try {
            $response = Http::timeout(30)
                ->withHeaders([
                    'x-goog-api-key' => $apiKey,
                    'Content-Type' => 'application/json',
                ])
                ->post($endpoint, [
                    'contents' => [
                        [
                            'parts' => [
                                [
                                    'text' => $this->buildPrompt($trimmed, $sourceLanguage, $targetLanguage),
                                ],
                            ],
                        ],
                    ],
                    'generationConfig' => [
                        'temperature' => 0.1,
                        'responseMimeType' => 'application/json',
                        'responseSchema' => [
                            'type' => 'OBJECT',
                            'properties' => [
                                'translated_text' => [
                                    'type' => 'STRING',
                                ],
                            ],
                            'required' => ['translated_text'],
                        ],
                    ],
                ]);
        } catch (ConnectionException) {
            throw new TranslationException('Could not connect to Gemini API for translation.');
        }

        if (! $response->successful()) {
            $status = $response->status();
            $errorMsg = $response->json('error.message') ?? "Gemini translation error (HTTP $status).";
            throw new TranslationException("Gemini translation error ($status): $errorMsg");
        }

        $payload = $response->json();
        $rawText = is_array($payload)
            ? ($payload['candidates'][0]['content']['parts'][0]['text'] ?? null)
            : null;

        if (! is_string($rawText) || trim($rawText) === '') {
            throw new TranslationException('Gemini API response did not contain a translation.');
        }

        $decoded = json_decode($rawText, true);
        if (! is_array($decoded) || ! is_string($decoded['translated_text'] ?? null)) {
            throw new TranslationException('Gemini API returned malformed translation JSON.');
        }

        return new TranslationResult(
            translatedText: trim($decoded['translated_text']),
            sourceLanguage: $sourceLanguage ?? 'unknown',
            targetLanguage: $targetLanguage,
            model: $model,
            promptTokens: (int) ($payload['usageMetadata']['promptTokenCount'] ?? 0),
            outputTokens: (int) ($payload['usageMetadata']['candidatesTokenCount'] ?? 0),
        );
    }

    private function buildPrompt(
        string $text,
        ?string $sourceLanguage,
        string $targetLanguage,
    ): string {
        $sourceLabel = self::LANGUAGE_LABELS[$sourceLanguage ?? 'unknown'] ?? 'unknown';
        $targetLabel = self::LANGUAGE_LABELS[$targetLanguage] ?? $targetLanguage;

        return implode("\n", [
            'You are a warm, accurate family conversation translator for English, Filipino/Tagalog, and Hiligaynon/Ilonggo.',
            "Source language: $sourceLabel.",
            "Target language: $targetLabel ($targetLanguage).",
            'Rules:',
            '1. Translate the full meaning naturally into the target language, preserving family tone and kinship terms.',
            '2. If the source contains code-switching (e.g., Hiligaynon-English or Taglish), translate the entire message cohesively into the target language.',
            '3. Return only the translated text in the JSON field translated_text.',
            '',
            "Original text:\n$text",
        ]);
    }
}
