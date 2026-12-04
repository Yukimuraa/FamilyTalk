<?php

namespace App\Jobs;

use App\Contracts\SpeechToTextService;
use App\Contracts\TranslationService;
use App\Models\Message;
use App\Models\MessageTranslation;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Throwable;

class ProcessVoiceMessageJob implements ShouldQueue
{
    use Queueable;

    public int $tries = 3;

    /**
     * @var array<int, int>
     */
    public array $backoff = [10, 30, 60];

    public function __construct(public readonly int $messageId)
    {
    }

    public function handle(
        SpeechToTextService $stt,
        TranslationService $translator,
    ): void {
        $message = Message::with([
            'sender:id,preferred_language',
            'conversation.familyGroup.users:id,preferred_language',
        ])->find($this->messageId);

        if (! $message || $message->unsent_at !== null || $message->type !== 'voice' || ! $message->audio_path) {
            return;
        }

        $disk = Storage::disk('local');
        if (! $disk->exists($message->audio_path)) {
            $message->update([
                'processing_status' => 'failed',
                'processing_error' => 'Audio file could not be found in private storage.',
            ]);

            return;
        }

        $markedProcessing = DB::transaction(function () {
            $locked = Message::query()->whereKey($this->messageId)->lockForUpdate()->first();
            if (! $locked || $locked->unsent_at !== null || $locked->type !== 'voice' || ! $locked->audio_path) {
                return false;
            }

            $locked->update([
                'processing_status' => 'processing',
                'processing_error' => null,
            ]);

            return true;
        });

        if (! $markedProcessing) {
            return;
        }

        try {
            $hint = $message->source_language ?: $message->sender?->preferred_language;
            $mime = $message->audio_mime_type ?: 'audio/webm';
            $fullPath = $disk->path($message->audio_path);

            $sttResult = $stt->transcribe($fullPath, $mime, $hint);

            $targetLanguages = $this->resolveTargetLanguages(
                $message,
                $sttResult->detectedLanguage
            );

            $translationsToSave = [];
            if (trim($sttResult->text) !== '') {
                foreach ($targetLanguages as $targetLanguage) {
                    $translation = $translator->translate(
                        $sttResult->text,
                        $sttResult->detectedLanguage,
                        $targetLanguage
                    );
                    $translationsToSave[] = [
                        'target_language' => $targetLanguage,
                        'translated_text' => $translation->translatedText,
                        'provider' => $translation->model,
                    ];
                }
            }

            DB::transaction(function () use ($sttResult, $translationsToSave) {
                $locked = Message::query()->whereKey($this->messageId)->lockForUpdate()->first();
                if (! $locked || $locked->unsent_at !== null || $locked->type !== 'voice') {
                    return;
                }

                $locked->update([
                    'transcript' => $sttResult->text,
                    'detected_language' => $sttResult->detectedLanguage,
                ]);

                foreach ($translationsToSave as $item) {
                    MessageTranslation::updateOrCreate(
                        [
                            'message_id' => $locked->id,
                            'target_language' => $item['target_language'],
                        ],
                        [
                            'translated_text' => $item['translated_text'],
                            'provider' => $item['provider'],
                        ]
                    );
                }

                $locked->update([
                    'processing_status' => 'completed',
                    'processing_error' => null,
                    'processed_at' => now(),
                ]);
            });
        } catch (Throwable $e) {
            $shouldFail = DB::transaction(function () use ($e) {
                $locked = Message::query()->whereKey($this->messageId)->lockForUpdate()->first();
                if (! $locked || $locked->unsent_at !== null) {
                    return false;
                }

                $locked->update([
                    'processing_status' => 'failed',
                    'processing_error' => Str::limit($e->getMessage(), 250),
                ]);

                return true;
            });

            if ($shouldFail) {
                throw $e;
            }
        }
    }

    public function failed(?Throwable $exception): void
    {
        DB::transaction(function () use ($exception) {
            $locked = Message::query()->whereKey($this->messageId)->lockForUpdate()->first();
            if (! $locked || $locked->unsent_at !== null) {
                return;
            }

            $locked->update([
                'processing_status' => 'failed',
                'processing_error' => Str::limit(
                    $exception?->getMessage() ?? 'Voice message processing failed.',
                    250
                ),
            ]);
        });
    }

    /**
     * Determine distinct member target languages that need translation.
     *
     * @return array<int, string>
     */
    private function resolveTargetLanguages(Message $message, string $detectedLanguage): array
    {
        $memberLanguages = $message->conversation?->familyGroup?->users
            ->pluck('preferred_language')
            ->filter(fn ($lang) => in_array($lang, ['en', 'fil', 'hil'], true))
            ->unique()
            ->values()
            ->all() ?? [];

        if (in_array($detectedLanguage, ['en', 'fil', 'hil'], true)) {
            return array_values(array_filter(
                $memberLanguages,
                fn (string $lang) => $lang !== $detectedLanguage
            ));
        }

        return $memberLanguages;
    }
}
