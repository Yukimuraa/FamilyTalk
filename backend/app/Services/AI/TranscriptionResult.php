<?php

namespace App\Services\AI;

/**
 * Structured result returned by a SpeechToTextService provider.
 */
final readonly class TranscriptionResult
{
    /**
     * @param  array<string, mixed>  $rawResponse
     */
    public function __construct(
        public string $text,
        public string $detectedLanguage,
        public string $model,
        public int $promptTokens = 0,
        public int $outputTokens = 0,
        public array $rawResponse = [],
    ) {}
}
