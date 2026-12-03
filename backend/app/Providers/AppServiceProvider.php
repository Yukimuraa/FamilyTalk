<?php

namespace App\Providers;

use App\Contracts\ConversationAssistantService;
use App\Contracts\SpeechToTextService;
use App\Contracts\TranslationService;
use App\Services\AI\GeminiConversationAssistantService;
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
        $this->app->bind(ConversationAssistantService::class, GeminiConversationAssistantService::class);
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        //
    }
}
