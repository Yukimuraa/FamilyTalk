<?php

namespace App\Services\AI;

use App\Contracts\ConversationAssistantService;

class GeminiConversationAssistantService implements ConversationAssistantService
{
    private const LANGUAGE_LABELS = [
        'en' => 'English',
        'fil' => 'Filipino / Tagalog',
        'hil' => 'Hiligaynon / Ilonggo',
        'mixed' => 'mixed (code-switched)',
        'unknown' => 'unknown',
    ];

    private const SUPPORTED_LANGUAGES = ['en', 'fil', 'hil'];

    private const EXPLAIN_MODES = ['simpler', 'slang'];

    private const REPLY_TONES = ['warm', 'polite', 'casual'];

    private const REWRITE_TONES = ['natural', 'friendly', 'polite'];

    public function __construct(
        private readonly GeminiClient $client,
    ) {}

    public function explainMessage(
        string $text,
        ?string $sourceLanguage,
        string $targetLanguage,
        string $mode = 'simpler',
    ): ExplainMessageResult {
        $trimmed = trim($text);
        if ($trimmed === '') {
            throw new ConversationAssistantException('Cannot explain an empty message.', 422);
        }

        $this->assertSupportedLanguage($targetLanguage);
        if (! in_array($mode, self::EXPLAIN_MODES, true)) {
            throw new ConversationAssistantException("Unsupported explain mode: $mode", 422);
        }

        $sourceLabel = self::LANGUAGE_LABELS[$sourceLanguage ?? 'unknown'] ?? 'unknown';
        $targetLabel = self::LANGUAGE_LABELS[$targetLanguage];

        $modeInstruction = $mode === 'slang'
            ? 'Focus on explaining slang, idioms, colloquialisms, and Filipino/Hiligaynon/English cultural expressions used in the message.'
            : 'Explain the message in clear, simple, everyday language that is easy for any family member to understand.';

        $prompt = implode("\n", [
            'You are a helpful family conversation assistant for English, Filipino/Tagalog, and Hiligaynon/Ilonggo.',
            "Source language: $sourceLabel.",
            "Respond in: $targetLabel ($targetLanguage).",
            "Task: $modeInstruction",
            'Rules:',
            '1. Preserve the speaker\'s actual intent without inventing facts.',
            '2. If a Hiligaynon/Ilonggo expression, idiom, or regional phrase is ambiguous or uncertain, clearly state that uncertainty instead of guessing.',
            '3. List notable phrases or expressions in key_phrases (empty array if none).',
            '4. Return valid JSON matching the schema.',
            '',
            "Message:\n$trimmed",
        ]);

        $response = $this->client->generateStructuredJson(
            prompt: $prompt,
            responseSchema: [
                'type' => 'OBJECT',
                'properties' => [
                    'explanation' => ['type' => 'STRING'],
                    'key_phrases' => [
                        'type' => 'ARRAY',
                        'items' => [
                            'type' => 'OBJECT',
                            'properties' => [
                                'phrase' => ['type' => 'STRING'],
                                'meaning' => ['type' => 'STRING'],
                            ],
                            'required' => ['phrase', 'meaning'],
                        ],
                    ],
                ],
                'required' => ['explanation', 'key_phrases'],
            ],
            temperature: 0.2,
        );

        $data = $response['data'];
        $explanation = is_string($data['explanation'] ?? null) ? trim($data['explanation']) : '';
        if ($explanation === '' || ! is_array($data['key_phrases'] ?? null)) {
            throw new ConversationAssistantException('AI assistant returned invalid explanation payload.', 502);
        }

        $keyPhrases = [];
        foreach ($data['key_phrases'] as $item) {
            if (! is_array($item)) {
                throw new ConversationAssistantException('AI assistant returned malformed key_phrases item.', 502);
            }
            $phrase = is_string($item['phrase'] ?? null) ? trim($item['phrase']) : '';
            $meaning = is_string($item['meaning'] ?? null) ? trim($item['meaning']) : '';
            if ($phrase === '' || $meaning === '') {
                throw new ConversationAssistantException('AI assistant returned incomplete key_phrases item.', 502);
            }
            $keyPhrases[] = [
                'phrase' => $phrase,
                'meaning' => $meaning,
            ];
        }

        return new ExplainMessageResult(
            explanation: $explanation,
            keyPhrases: $keyPhrases,
            mode: $mode,
            targetLanguage: $targetLanguage,
            model: $response['model'],
            promptTokens: $response['promptTokens'],
            outputTokens: $response['outputTokens'],
        );
    }

    public function suggestReplies(
        string $selectedText,
        ?string $sourceLanguage,
        string $targetLanguage,
        array $recentContext,
        string $tone = 'warm',
    ): SuggestRepliesResult {
        $trimmed = trim($selectedText);
        if ($trimmed === '') {
            throw new ConversationAssistantException('Cannot suggest replies for an empty message.', 422);
        }

        $this->assertSupportedLanguage($targetLanguage);
        if (! in_array($tone, self::REPLY_TONES, true)) {
            throw new ConversationAssistantException("Unsupported reply tone: $tone", 422);
        }

        $sourceLabel = self::LANGUAGE_LABELS[$sourceLanguage ?? 'unknown'] ?? 'unknown';
        $targetLabel = self::LANGUAGE_LABELS[$targetLanguage];

        $contextLines = [];
        foreach (array_slice($recentContext, -5) as $entry) {
            $name = trim((string) ($entry['sender_name'] ?? 'Family member'));
            $body = trim((string) ($entry['text'] ?? ''));
            if ($body !== '') {
                $contextLines[] = "$name: $body";
            }
        }
        $contextBlock = $contextLines === []
            ? '(No prior messages provided)'
            : implode("\n", $contextLines);

        $prompt = implode("\n", [
            'You are a warm, respectful family conversation assistant for English, Filipino/Tagalog, and Hiligaynon/Ilonggo.',
            "Selected message language: $sourceLabel.",
            "Suggested replies must be written in: $targetLabel ($targetLanguage).",
            "Preferred reply tone: $tone.",
            'Rules:',
            '1. Generate 3 short, natural reply options appropriate for a family chat.',
            '2. Base suggestions strictly on the provided context and selected message; do not invent facts.',
            '3. If the selected message contains an uncertain Hiligaynon/Ilonggo expression, keep replies polite and safe.',
            '4. Return valid JSON matching the schema.',
            '',
            "Recent conversation context:\n$contextBlock",
            '',
            "Selected message to reply to:\n$trimmed",
        ]);

        $response = $this->client->generateStructuredJson(
            prompt: $prompt,
            responseSchema: [
                'type' => 'OBJECT',
                'properties' => [
                    'suggestions' => [
                        'type' => 'ARRAY',
                        'items' => [
                            'type' => 'OBJECT',
                            'properties' => [
                                'reply' => ['type' => 'STRING'],
                                'tone' => ['type' => 'STRING'],
                            ],
                            'required' => ['reply', 'tone'],
                        ],
                    ],
                ],
                'required' => ['suggestions'],
            ],
            temperature: 0.4,
        );

        $data = $response['data'];
        if (! is_array($data['suggestions'] ?? null) || $data['suggestions'] === []) {
            throw new ConversationAssistantException('AI assistant returned invalid suggestions payload.', 502);
        }

        $suggestions = [];
        foreach ($data['suggestions'] as $item) {
            if (! is_array($item)) {
                throw new ConversationAssistantException('AI assistant returned malformed suggestion item.', 502);
            }
            $reply = is_string($item['reply'] ?? null) ? trim($item['reply']) : '';
            $itemTone = is_string($item['tone'] ?? null) ? trim($item['tone']) : $tone;
            if ($reply === '') {
                throw new ConversationAssistantException('AI assistant returned an empty suggestion reply.', 502);
            }
            $suggestions[] = [
                'reply' => $reply,
                'tone' => $itemTone !== '' ? $itemTone : $tone,
            ];
        }

        return new SuggestRepliesResult(
            suggestions: $suggestions,
            targetLanguage: $targetLanguage,
            model: $response['model'],
            promptTokens: $response['promptTokens'],
            outputTokens: $response['outputTokens'],
        );
    }

    public function rewriteDraft(
        string $draftText,
        string $tone,
        string $targetLanguage,
    ): RewriteDraftResult {
        $trimmed = trim($draftText);
        if ($trimmed === '') {
            throw new ConversationAssistantException('Draft message cannot be empty.', 422);
        }

        $this->assertSupportedLanguage($targetLanguage);
        if (! in_array($tone, self::REWRITE_TONES, true)) {
            throw new ConversationAssistantException("Unsupported rewrite tone: $tone", 422);
        }

        $targetLabel = self::LANGUAGE_LABELS[$targetLanguage];

        $prompt = implode("\n", [
            'You are a careful family message editor for English, Filipino/Tagalog, and Hiligaynon/Ilonggo.',
            "Target language: $targetLabel ($targetLanguage).",
            "Target tone: $tone.",
            'Rules:',
            '1. Rewrite the draft so it sounds more natural, respectful, and aligned with the requested tone.',
            '2. Strictly preserve the original meaning, intent, and key details without adding or removing facts.',
            '3. Return only the rewritten text in the JSON field rewritten_text.',
            '',
            "Draft message:\n$trimmed",
        ]);

        $response = $this->client->generateStructuredJson(
            prompt: $prompt,
            responseSchema: [
                'type' => 'OBJECT',
                'properties' => [
                    'rewritten_text' => ['type' => 'STRING'],
                ],
                'required' => ['rewritten_text'],
            ],
            temperature: 0.3,
        );

        $rewritten = is_string($response['data']['rewritten_text'] ?? null)
            ? trim($response['data']['rewritten_text'])
            : '';
        if ($rewritten === '') {
            throw new ConversationAssistantException('AI assistant returned an empty rewrite.', 502);
        }

        return new RewriteDraftResult(
            rewrittenText: $rewritten,
            tone: $tone,
            targetLanguage: $targetLanguage,
            model: $response['model'],
            promptTokens: $response['promptTokens'],
            outputTokens: $response['outputTokens'],
        );
    }

    private function assertSupportedLanguage(string $language): void
    {
        if (! in_array($language, self::SUPPORTED_LANGUAGES, true)) {
            throw new ConversationAssistantException("Unsupported target language: $language", 422);
        }
    }
}
