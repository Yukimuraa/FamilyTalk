<?php

namespace App\Http\Controllers\Api;

use App\Contracts\ConversationAssistantService;
use App\Http\Controllers\Controller;
use App\Models\Conversation;
use App\Models\Message;
use App\Services\AI\ConversationAssistantException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;

class ConversationAssistantController extends Controller
{
    private const SUPPORTED_LANGUAGES = ['en', 'fil', 'hil'];

    public function __construct(
        private readonly ConversationAssistantService $assistant,
    ) {}

    public function explain(Request $request, Message $message): JsonResponse
    {
        Gate::authorize('view', $message->conversation);

        if ($message->isUnsent() || $message->isDeletedForUser($request->user()->id)) {
            return response()->json([
                'message' => 'This message is unavailable for AI assistance.',
            ], 422);
        }

        $validated = $request->validate([
            'mode' => ['sometimes', 'string', 'in:simpler,slang'],
            'target_language' => ['sometimes', 'string', 'in:en,fil,hil'],
        ]);

        $text = $this->extractMessageText($message);
        if ($text === null) {
            return response()->json([
                'message' => $message->type === 'voice'
                    ? 'Voice message transcript is not available yet.'
                    : 'Message text is unavailable.',
            ], 422);
        }

        $mode = $validated['mode'] ?? 'simpler';
        $targetLanguage = $this->resolveTargetLanguage(
            $validated['target_language'] ?? null,
            $request->user()->preferred_language,
        );
        $sourceLanguage = $message->detected_language ?: $message->source_language;

        try {
            $result = $this->assistant->explainMessage(
                text: $text,
                sourceLanguage: $sourceLanguage,
                targetLanguage: $targetLanguage,
                mode: $mode,
            );
        } catch (ConversationAssistantException $e) {
            Log::warning('assistant.explain.failed', [
                'message_id' => $message->id,
                'status' => $e->statusCode,
            ]);

            return response()->json(['message' => $e->getMessage()], $e->statusCode);
        }

        Log::info('assistant.explain.ok', [
            'message_id' => $message->id,
            'mode' => $result->mode,
            'target_language' => $result->targetLanguage,
            'prompt_tokens' => $result->promptTokens,
            'output_tokens' => $result->outputTokens,
        ]);

        return response()->json([
            'explanation' => $result->explanation,
            'key_phrases' => $result->keyPhrases,
            'mode' => $result->mode,
            'target_language' => $result->targetLanguage,
            'model' => $result->model,
        ]);
    }

    public function suggestReplies(Request $request, Message $message): JsonResponse
    {
        Gate::authorize('view', $message->conversation);
        Gate::authorize('sendMessage', $message->conversation);

        if ($message->isUnsent() || $message->isDeletedForUser($request->user()->id)) {
            return response()->json([
                'message' => 'This message is unavailable for AI assistance.',
            ], 422);
        }

        $validated = $request->validate([
            'target_language' => ['sometimes', 'string', 'in:en,fil,hil'],
            'tone' => ['sometimes', 'string', 'in:warm,polite,casual'],
        ]);

        $selectedText = $this->extractMessageText($message);
        if ($selectedText === null) {
            return response()->json([
                'message' => $message->type === 'voice'
                    ? 'Voice message transcript is not available yet.'
                    : 'Message text is unavailable.',
            ], 422);
        }

        $targetLanguage = $this->resolveTargetLanguage(
            $validated['target_language'] ?? null,
            $request->user()->preferred_language,
        );
        $tone = $validated['tone'] ?? 'warm';
        $sourceLanguage = $message->detected_language ?: $message->source_language;

        // Strictly scope context to at most 5 preceding messages in the same conversation.
        $preceding = Message::query()
            ->where('conversation_id', $message->conversation_id)
            ->where('id', '<', $message->id)
            ->whereNull('unsent_at')
            ->whereDoesntHave('deletions', fn ($q) => $q->where('user_id', $request->user()->id))
            ->with('sender:id,name')
            ->orderByDesc('id')
            ->limit(5)
            ->get()
            ->reverse()
            ->values();

        $recentContext = [];
        foreach ($preceding as $item) {
            $itemText = $this->extractMessageText($item);
            if ($itemText === null) {
                continue;
            }
            $recentContext[] = [
                'sender_name' => $item->sender?->name ?? 'Family member',
                'text' => Str::limit($itemText, 400, '...'),
            ];
        }

        try {
            $result = $this->assistant->suggestReplies(
                selectedText: Str::limit($selectedText, 800, '...'),
                sourceLanguage: $sourceLanguage,
                targetLanguage: $targetLanguage,
                recentContext: $recentContext,
                tone: $tone,
            );
        } catch (ConversationAssistantException $e) {
            Log::warning('assistant.suggest_replies.failed', [
                'message_id' => $message->id,
                'status' => $e->statusCode,
            ]);

            return response()->json(['message' => $e->getMessage()], $e->statusCode);
        }

        Log::info('assistant.suggest_replies.ok', [
            'message_id' => $message->id,
            'context_count' => count($recentContext),
            'target_language' => $result->targetLanguage,
            'prompt_tokens' => $result->promptTokens,
            'output_tokens' => $result->outputTokens,
        ]);

        return response()->json([
            'suggestions' => $result->suggestions,
            'target_language' => $result->targetLanguage,
            'model' => $result->model,
        ]);
    }

    public function rewrite(Request $request, Conversation $conversation): JsonResponse
    {
        Gate::authorize('sendMessage', $conversation);

        $validated = $request->validate([
            'draft' => ['required', 'string', 'max:2000'],
            'tone' => ['sometimes', 'string', 'in:natural,friendly,polite'],
            'target_language' => ['sometimes', 'string', 'in:en,fil,hil'],
        ]);

        $draft = trim($validated['draft']);
        if ($draft === '') {
            return response()->json([
                'message' => 'Draft message cannot be empty.',
                'errors' => ['draft' => ['Draft message cannot be empty.']],
            ], 422);
        }

        $tone = $validated['tone'] ?? 'natural';
        $targetLanguage = $this->resolveTargetLanguage(
            $validated['target_language'] ?? null,
            $request->user()->preferred_language,
        );

        try {
            $result = $this->assistant->rewriteDraft(
                draftText: $draft,
                tone: $tone,
                targetLanguage: $targetLanguage,
            );
        } catch (ConversationAssistantException $e) {
            Log::warning('assistant.rewrite.failed', [
                'conversation_id' => $conversation->id,
                'status' => $e->statusCode,
            ]);

            return response()->json(['message' => $e->getMessage()], $e->statusCode);
        }

        Log::info('assistant.rewrite.ok', [
            'conversation_id' => $conversation->id,
            'tone' => $result->tone,
            'target_language' => $result->targetLanguage,
            'prompt_tokens' => $result->promptTokens,
            'output_tokens' => $result->outputTokens,
        ]);

        return response()->json([
            'rewritten_text' => $result->rewrittenText,
            'tone' => $result->tone,
            'target_language' => $result->targetLanguage,
            'model' => $result->model,
        ]);
    }

    private function extractMessageText(Message $message): ?string
    {
        $raw = $message->type === 'voice'
            ? (string) ($message->transcript ?? '')
            : (string) ($message->body ?? '');

        $trimmed = trim($raw);

        return $trimmed === '' ? null : $trimmed;
    }

    private function resolveTargetLanguage(?string $requested, ?string $userPreferred): string
    {
        if ($requested !== null && in_array($requested, self::SUPPORTED_LANGUAGES, true)) {
            return $requested;
        }

        if ($userPreferred !== null && in_array($userPreferred, self::SUPPORTED_LANGUAGES, true)) {
            return $userPreferred;
        }

        return 'en';
    }
}
