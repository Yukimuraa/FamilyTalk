<?php

namespace App\Contracts;

use App\Services\AI\TranscriptionResult;

interface SpeechToTextService
{
    /**
     * Transcribe a local audio file into verbatim text and identify its language.
     *
     * @param  string  $absolutePath  Local filesystem path to the audio file.
     * @param  string  $mimeType      Audio MIME type (e.g., audio/webm, audio/mp4, audio/wav).
     * @param  string|null  $languageHint  Optional expected language code ('en', 'fil', 'hil').
     */
    public function transcribe(
        string $absolutePath,
        string $mimeType,
        ?string $languageHint = null,
    ): TranscriptionResult;
}
