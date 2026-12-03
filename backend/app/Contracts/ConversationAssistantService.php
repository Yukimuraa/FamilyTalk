<?php

namespace App\Contracts;

use App\Services\AI\ExplainMessageResult;
use App\Services\AI\RewriteDraftResult;
use App\Services\AI\SuggestRepliesResult;

interface ConversationAssistantService
{
    /**
     * Explain a selected message in simpler language or break down slang/cultural expressions.
     */
    public function explainMessage(
        string $text,
        ?string $sourceLanguage,
        string $targetLanguage,
        string $mode = 'simpler',
    ): ExplainMessageResult;

    /**
     * Generate suggested replies for a selected message using minimal recent context.
     *
     * @param  array<int, array{sender_name: string, text: string}>  $recentContext
     */
    public function suggestReplies(
        string $selectedText,
        ?string $sourceLanguage,
        string $targetLanguage,
        array $recentContext,
        string $tone = 'warm',
    ): SuggestRepliesResult;

    /**
     * Rewrite a user's draft message into the requested tone while preserving meaning.
     */
    public function rewriteDraft(
        string $draftText,
        string $tone,
        string $targetLanguage,
    ): RewriteDraftResult;
}
