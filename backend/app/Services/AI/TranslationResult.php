<?php

namespace App\Services\AI;

/**
 * Structured result returned by a TranslationService provider.
 */
final readonly class TranslationResult
{
    public function __construct(
        public string $translatedText,
        public string $sourceLanguage,
        public string $targetLanguage,
        public string $model,
        public int $promptTokens = 0,
        public int $outputTokens = 0,
    ) {}
}
