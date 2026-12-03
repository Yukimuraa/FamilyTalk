<?php

namespace App\Services\AI;

readonly class ExplainMessageResult
{
    /**
     * @param  array<int, array{phrase: string, meaning: string}>  $keyPhrases
     */
    public function __construct(
        public string $explanation,
        public array $keyPhrases,
        public string $mode,
        public string $targetLanguage,
        public string $model,
        public int $promptTokens = 0,
        public int $outputTokens = 0,
    ) {}
}
