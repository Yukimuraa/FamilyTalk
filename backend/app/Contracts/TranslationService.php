<?php

namespace App\Contracts;

use App\Services\AI\TranslationResult;

interface TranslationService
{
    /**
     * Translate text from a detected/source language into a target family language.
     *
     * @param  string  $text            Original verbatim text.
     * @param  string|null  $sourceLanguage  Detected language ('en', 'fil', 'hil', 'mixed', 'unknown').
     * @param  string  $targetLanguage  Target language ('en', 'fil', 'hil').
     */
    public function translate(
        string $text,
        ?string $sourceLanguage,
        string $targetLanguage,
    ): TranslationResult;
}
