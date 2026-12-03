<?php

namespace App\Services\AI;

readonly class SuggestRepliesResult
{
    /**
     * @param  array<int, array{reply: string, tone: string}>  $suggestions
     */
    public function __construct(
        public array $suggestions,
        public string $targetLanguage,
        public string $model,
        public int $promptTokens = 0,
        public int $outputTokens = 0,
    ) {}
}
