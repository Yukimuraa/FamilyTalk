<?php

namespace Tests\Feature;

use App\Contracts\SpeechToTextService;
use App\Services\AI\GeminiSpeechToTextService;
use App\Services\AI\SpeechToTextException;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class PhaseFourASttExperimentTest extends TestCase
{
    public function test_gemini_stt_service_parses_structured_transcript_and_preserves_hiligaynon(): void
    {
        config()->set('services.gemini.api_key', 'test-secret-key');
        config()->set('services.gemini.model', 'gemini-2.5-flash');

        $tmpFile = tempnam(sys_get_temp_dir(), 'ft_stt_').'.webm';
        file_put_contents($tmpFile, 'fake-webm-bytes');

        try {
            Http::fake([
                'generativelanguage.googleapis.com/*' => Http::response([
                    'candidates' => [[
                        'content' => [
                            'parts' => [[
                                'text' => json_encode([
                                    'transcript' => 'Maayong aga sa inyo tanan. Nagkaon na kamo?',
                                    'detected_language' => 'hil',
                                ]),
                            ]],
                        ],
                    ]],
                    'usageMetadata' => [
                        'promptTokenCount' => 420,
                        'candidatesTokenCount' => 24,
                    ],
                ], 200),
            ]);

            $service = app(SpeechToTextService::class);
            $this->assertInstanceOf(GeminiSpeechToTextService::class, $service);

            $result = $service->transcribe($tmpFile, 'video/webm;codecs=opus', 'hil');

            $this->assertSame('Maayong aga sa inyo tanan. Nagkaon na kamo?', $result->text);
            $this->assertSame('hil', $result->detectedLanguage);
            $this->assertSame('gemini-2.5-flash', $result->model);
            $this->assertSame(420, $result->promptTokens);
            $this->assertSame(24, $result->outputTokens);

            Http::assertSent(function ($request) {
                $parts = $request['contents'][0]['parts'] ?? [];
                $mime = $parts[1]['inline_data']['mime_type'] ?? '';

                return $request->hasHeader('x-goog-api-key', 'test-secret-key')
                    && $mime === 'audio/webm';
            });
        } finally {
            @unlink($tmpFile);
        }
    }

    public function test_gemini_stt_handles_missing_key_unsupported_mime_and_malformed_json(): void
    {
        $tmpFile = tempnam(sys_get_temp_dir(), 'ft_stt_').'.webm';
        file_put_contents($tmpFile, 'fake-bytes');

        try {
            config()->set('services.gemini.api_key', '');
            $service = new GeminiSpeechToTextService;

            try {
                $service->transcribe($tmpFile, 'audio/webm');
                $this->fail('Expected SpeechToTextException for missing API key.');
            } catch (SpeechToTextException $e) {
                $this->assertStringContainsString('GEMINI_API_KEY', $e->getMessage());
            }

            config()->set('services.gemini.api_key', 'test-secret-key');

            try {
                $service->transcribe($tmpFile, 'application/pdf');
                $this->fail('Expected SpeechToTextException for unsupported MIME.');
            } catch (SpeechToTextException $e) {
                $this->assertStringContainsString('Unsupported audio MIME type', $e->getMessage());
            }

            Http::fake([
                'generativelanguage.googleapis.com/*' => Http::response([
                    'candidates' => [[
                        'content' => [
                            'parts' => [[
                                'text' => 'not-valid-json{{{',
                            ]],
                        ],
                    ]],
                ], 200),
            ]);

            try {
                $service->transcribe($tmpFile, 'audio/webm');
                $this->fail('Expected SpeechToTextException for malformed JSON.');
            } catch (SpeechToTextException $e) {
                $this->assertStringContainsString('malformed', $e->getMessage());
            }
        } finally {
            @unlink($tmpFile);
        }
    }

    public function test_experiment_stt_artisan_command_runs_both_hint_conditions_on_manifest(): void
    {
        config()->set('services.gemini.api_key', 'test-secret-key');
        config()->set('services.gemini.model', 'gemini-2.5-flash');

        $dir = sys_get_temp_dir().DIRECTORY_SEPARATOR.'ft_exp_'.uniqid();
        mkdir($dir, 0777, true);
        $clipPath = $dir.DIRECTORY_SEPARATOR.'hil_clip.webm';
        file_put_contents($clipPath, 'fake-webm-bytes');

        $manifestPath = $dir.DIRECTORY_SEPARATOR.'manifest.json';
        file_put_contents($manifestPath, json_encode([[
            'label' => 'hil_test',
            'file' => 'hil_clip.webm',
            'speaker' => 'Speaker B',
            'expected_language' => 'hil',
            'expected_transcript' => 'Diin kamo makadto karon?',
        ]]));

        Http::fake([
            'generativelanguage.googleapis.com/*' => Http::response([
                'candidates' => [[
                    'content' => [
                        'parts' => [[
                            'text' => json_encode([
                                'transcript' => 'Diin kamo makadto karon?',
                                'detected_language' => 'hil',
                            ]),
                        ]],
                    ],
                ]],
                'usageMetadata' => [
                    'promptTokenCount' => 300,
                    'candidatesTokenCount' => 15,
                ],
            ], 200),
        ]);

        try {
            $this->artisan('familytalk:experiment-stt', [
                'path' => $manifestPath,
                '--both-hints' => true,
            ])
                ->expectsOutputToContain('no-hint')
                ->expectsOutputToContain('hint:hil')
                ->assertSuccessful();
        } finally {
            @unlink($clipPath);
            @unlink($manifestPath);
            @rmdir($dir);
        }
    }
}
