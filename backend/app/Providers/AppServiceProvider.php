<?php

namespace App\Providers;

use App\Contracts\SpeechToTextService;
use App\Contracts\TranslationService;
use App\Services\AI\GeminiSpeechToTextService;
use App\Services\AI\GeminiTranslationService;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        $this->app->bind(SpeechToTextService::class, GeminiSpeechToTextService::class);
        $this->app->bind(TranslationService::class, GeminiTranslationService::class);
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        //
    }
}
