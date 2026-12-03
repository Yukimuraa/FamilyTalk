<?php

namespace App\Services\AI;

readonly class RewriteDraftResult
{
    public function __construct(
        public string $rewrittenText,
        public string $tone,
        public string $targetLanguage,
        public string $model,
        public int $promptTokens = 0,
        public int $outputTokens = 0,
    ) {}
}
