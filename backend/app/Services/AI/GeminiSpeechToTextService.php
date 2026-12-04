<?php

namespace App\Services\AI;

use App\Contracts\SpeechToTextService;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;

class GeminiSpeechToTextService implements SpeechToTextService
{
    /**
     * Normalized audio MIME types accepted for Chrome WebM/Opus and standard mobile audio.
     *
     * @var array<string, string>
     */
    private const SUPPORTED_MIMES = [
        'audio/webm' => 'audio/webm',
        'video/webm' => 'audio/webm',
        'audio/ogg' => 'audio/ogg',
        'application/ogg' => 'audio/ogg',
        'audio/mp4' => 'audio/mp4',
        'audio/x-m4a' => 'audio/mp4',
        'audio/m4a' => 'audio/mp4',
        'audio/mpeg' => 'audio/mpeg',
        'audio/mp3' => 'audio/mpeg',
        'audio/wav' => 'audio/wav',
        'audio/x-wav' => 'audio/wav',
        'audio/wave' => 'audio/wav',
    ];

    public function transcribe(
        string $absolutePath,
        string $mimeType,
        ?string $languageHint = null,
    ): TranscriptionResult {
        $apiKey = trim((string) config('services.gemini.api_key', ''));
        if ($apiKey === '') {
            throw new SpeechToTextException(
                'Gemini API key is not configured. Set GEMINI_API_KEY in backend/.env.'
            );
        }

        if (! is_file($absolutePath) || ! is_readable($absolutePath)) {
            throw new SpeechToTextException("Audio file not found or unreadable: $absolutePath");
        }

        $baseMime = strtolower(trim(explode(';', $mimeType)[0]));
        $normalizedMime = self::SUPPORTED_MIMES[$baseMime] ?? null;
        if ($normalizedMime === null) {
            throw new SpeechToTextException("Unsupported audio MIME type: $mimeType");
        }

        $rawBytes = file_get_contents($absolutePath);
        if ($rawBytes === false || $rawBytes === '') {
            throw new SpeechToTextException("Audio file is empty: $absolutePath");
        }

        $model = (string) config('services.gemini.model', 'gemini-2.5-flash');
        $baseUrl = rtrim((string) config('services.gemini.base_url', 'https://generativelanguage.googleapis.com/v1beta'), '/');
        $endpoint = "$baseUrl/models/$model:generateContent";

        try {
            $response = Http::timeout(45)
                ->withHeaders([
                    'x-goog-api-key' => $apiKey,
                    'Content-Type' => 'application/json',
                ])
                ->post($endpoint, [
                    'contents' => [
                        [
                            'parts' => [
                                [
                                    'text' => $this->buildPrompt($languageHint),
                                ],
                                [
                                    'inline_data' => [
                                        'mime_type' => $normalizedMime,
                                        'data' => base64_encode($rawBytes),
                                    ],
                                ],
                            ],
                        ],
                    ],
                    'generationConfig' => [
                        'temperature' => 0.0,
                        'responseMimeType' => 'application/json',
                        'responseSchema' => [
                            'type' => 'OBJECT',
                            'properties' => [
                                'transcript' => [
                                    'type' => 'STRING',
                                ],
                                'detected_language' => [
                                    'type' => 'STRING',
                                    'enum' => ['en', 'fil', 'hil', 'mixed', 'unknown'],
                                ],
                            ],
                            'required' => ['transcript', 'detected_language'],
                        ],
                    ],
                ]);
        } catch (ConnectionException) {
            throw new SpeechToTextException('Could not connect to Gemini API (network/timeout error).');
        }

        if (! $response->successful()) {
            $status = $response->status();
            $errorMsg = $response->json('error.message') ?? "Gemini API returned HTTP $status.";
            throw new SpeechToTextException("Gemini API error ($status): $errorMsg");
        }

        $payload = $response->json();
        if (! is_array($payload)) {
            throw new SpeechToTextException('Gemini API returned a non-JSON response.');
        }

        $rawText = $payload['candidates'][0]['content']['parts'][0]['text'] ?? null;
        if (! is_string($rawText) || trim($rawText) === '') {
            throw new SpeechToTextException('Gemini API response did not contain a transcript.');
        }

        $decoded = json_decode($rawText, true);
        if (! is_array($decoded) || ! isset($decoded['transcript']) || ! is_string($decoded['transcript'])) {
            throw new SpeechToTextException('Gemini API returned malformed transcription JSON.');
        }

        $detected = is_string($decoded['detected_language'] ?? null)
            ? $decoded['detected_language']
            : 'unknown';

        return new TranscriptionResult(
            text: $decoded['transcript'],
            detectedLanguage: $detected,
            model: $model,
            promptTokens: (int) ($payload['usageMetadata']['promptTokenCount'] ?? 0),
            outputTokens: (int) ($payload['usageMetadata']['candidatesTokenCount'] ?? 0),
            rawResponse: [
                'detected_language' => $detected,
                'usage' => $payload['usageMetadata'] ?? [],
            ],
        );
    }

    private function buildPrompt(?string $languageHint): string
    {
        $hintClause = $languageHint !== null && trim($languageHint) !== ''
            ? "Optional speaker language hint: '$languageHint'. Use this only as context; still transcribe and classify what was actually spoken."
            : 'No language hint is provided; identify the spoken language from the audio itself.';

        return implode("\n", [
            'You are a verbatim speech-to-text transcriber for a multilingual family app supporting English (en), Filipino/Tagalog (fil), and Hiligaynon/Ilonggo (hil).',
            'Rules:',
            '1. Transcribe the audio verbatim in the exact language(s) spoken.',
            '2. Preserve Hiligaynon/Ilonggo vocabulary, particles, and affixes exactly as spoken (for example: maayong, aga, udto, hapon, gab-i, subong, kagina, bwas, diri, dira, didto, diin, sin-o, ngaa, bala, gid, lang, sang, kon, kay, indi, huo, wala, ari, ara, ato, inyo, aton, kamo, tanan, hambal, bakal, gin-, nag-, naga-, maga-).',
            '3. Do NOT replace unfamiliar Hiligaynon words or syllables with guessed Tagalog words (such as turning "maayong" into "ayong" or "yung", "kagina" into "kanina", or "subong" into "ngayon") or guessed English words. Never silently rewrite the speaker\'s original meaning.',
            '4. Preserve code-switching (such as Hiligaynon-English or Taglish) verbatim.',
            '5. Do NOT translate the audio.',
            '6. Return detected_language as one of: en, fil, hil, mixed, unknown.',
            $hintClause,
        ]);
    }
}
