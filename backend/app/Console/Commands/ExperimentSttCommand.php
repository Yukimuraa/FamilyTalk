<?php

namespace App\Console\Commands;

use App\Contracts\SpeechToTextService;
use App\Services\AI\SpeechToTextException;
use Illuminate\Console\Command;

class ExperimentSttCommand extends Command
{
    protected $signature = 'familytalk:experiment-stt
        {path? : Path to a manifest.json or a single audio file}
        {--hint= : Optional language hint for single-file runs (en, fil, hil)}
        {--both-hints : Run each manifest entry both without a hint and with expected_language as hint}
        {--report= : Optional file path to save a Markdown experiment report}';

    protected $description = 'Run standalone Phase 4A Speech-to-Text feasibility experiment via SpeechToTextService';

    /**
     * @var array<string, string>
     */
    private const EXT_TO_MIME = [
        'webm' => 'audio/webm',
        'ogg' => 'audio/ogg',
        'm4a' => 'audio/mp4',
        'mp4' => 'audio/mp4',
        'mp3' => 'audio/mpeg',
        'wav' => 'audio/wav',
    ];

    public function handle(SpeechToTextService $stt): int
    {
        $target = $this->argument('path')
            ?? storage_path('app/stt_experiment/manifest.json');

        if (! file_exists($target)) {
            $this->error("Target path not found: $target");
            $this->line('Copy storage/app/stt_experiment/manifest.example.json to manifest.json and add your Chrome recordings, or pass a single audio file path.');

            return self::FAILURE;
        }

        $entries = $this->loadEntries($target);
        if ($entries === null) {
            return self::FAILURE;
        }

        $bothHints = (bool) $this->option('both-hints');
        $rows = [];
        $totalPromptTokens = 0;
        $totalOutputTokens = 0;
        $failures = 0;

        foreach ($entries as $entry) {
            $conditions = $bothHints && ! empty($entry['expected_language'])
                ? [null, $entry['expected_language']]
                : [$entry['hint'] ?? null];

            foreach ($conditions as $hint) {
                $conditionLabel = $hint ? "hint:$hint" : 'no-hint';
                $audioPath = $entry['file'];
                $mime = $this->detectMime($audioPath);

                try {
                    $result = $stt->transcribe($audioPath, $mime, $hint);
                    $totalPromptTokens += $result->promptTokens;
                    $totalOutputTokens += $result->outputTokens;

                    $rows[] = [
                        'label' => $entry['label'],
                        'speaker' => $entry['speaker'],
                        'condition' => $conditionLabel,
                        'expected_lang' => $entry['expected_language'] ?: '-',
                        'detected_lang' => $result->detectedLanguage,
                        'expected' => $entry['expected_transcript'] ?: '-',
                        'actual' => $result->text,
                        'model' => $result->model,
                        'status' => 'OK',
                    ];
                } catch (SpeechToTextException $e) {
                    $failures++;
                    $rows[] = [
                        'label' => $entry['label'],
                        'speaker' => $entry['speaker'],
                        'condition' => $conditionLabel,
                        'expected_lang' => $entry['expected_language'] ?: '-',
                        'detected_lang' => '-',
                        'expected' => $entry['expected_transcript'] ?: '-',
                        'actual' => $e->getMessage(),
                        'model' => (string) config('services.gemini.model', 'gemini-2.5-flash'),
                        'status' => 'ERROR',
                    ];
                }
            }
        }

        $this->renderReport($rows, $totalPromptTokens, $totalOutputTokens, $failures);

        $reportPath = $this->option('report');
        if (is_string($reportPath) && trim($reportPath) !== '') {
            $this->writeMarkdownReport($reportPath, $rows, $totalPromptTokens, $totalOutputTokens);
            $this->info("Markdown report written to: $reportPath");
        }

        return $failures > 0 ? self::FAILURE : self::SUCCESS;
    }

    /**
     * @return array<int, array<string, mixed>>|null
     */
    private function loadEntries(string $target): ?array
    {
        if (str_ends_with(strtolower($target), '.json')) {
            $raw = file_get_contents($target);
            $decoded = is_string($raw) ? json_decode($raw, true) : null;
            if (! is_array($decoded)) {
                $this->error("Malformed manifest JSON: $target");

                return null;
            }

            $baseDir = dirname($target);
            $entries = [];
            foreach ($decoded as $item) {
                if (! is_array($item) || empty($item['file'])) {
                    continue;
                }
                $file = (string) $item['file'];
                $resolved = str_starts_with($file, '/') || preg_match('/^[A-Za-z]:[\\\\\\/]/', $file)
                    ? $file
                    : $baseDir.DIRECTORY_SEPARATOR.$file;

                $entries[] = [
                    'label' => (string) ($item['label'] ?? basename($file)),
                    'file' => $resolved,
                    'speaker' => (string) ($item['speaker'] ?? 'Speaker 1'),
                    'expected_language' => (string) ($item['expected_language'] ?? ''),
                    'expected_transcript' => (string) ($item['expected_transcript'] ?? ''),
                    'hint' => isset($item['hint']) ? (string) $item['hint'] : null,
                ];
            }

            if ($entries === []) {
                $this->error('Manifest contains no valid audio entries.');

                return null;
            }

            return $entries;
        }

        return [[
            'label' => basename($target),
            'file' => $target,
            'speaker' => 'Speaker 1',
            'expected_language' => (string) ($this->option('hint') ?? ''),
            'expected_transcript' => '',
            'hint' => $this->option('hint') ? (string) $this->option('hint') : null,
        ]];
    }

    private function detectMime(string $path): string
    {
        $ext = strtolower(pathinfo($path, PATHINFO_EXTENSION));
        if (isset(self::EXT_TO_MIME[$ext])) {
            return self::EXT_TO_MIME[$ext];
        }

        if (is_file($path)) {
            $detected = @mime_content_type($path);
            if (is_string($detected) && $detected !== '') {
                return $detected;
            }
        }

        return 'application/octet-stream';
    }

    /**
     * @param  array<int, array<string, string>>  $rows
     */
    private function renderReport(
        array $rows,
        int $promptTokens,
        int $outputTokens,
        int $failures,
    ): void {
        $model = $rows[0]['model'] ?? (string) config('services.gemini.model', 'gemini-2.5-flash');
        $estimatedUsd = ($promptTokens / 1_000_000) * 1.00 + ($outputTokens / 1_000_000) * 2.50;

        $this->newLine();
        $this->info("Phase 4A STT Experiment Report (Model: $model)");
        $this->table(
            ['Label', 'Speaker', 'Condition', 'Exp', 'Det', 'Status', 'Actual Transcript'],
            array_map(fn ($r) => [
                $r['label'],
                $r['speaker'],
                $r['condition'],
                $r['expected_lang'],
                $r['detected_lang'],
                $r['status'],
                mb_strimwidth($r['actual'], 0, 72, '...'),
            ], $rows)
        );

        foreach ($rows as $row) {
            $this->line("─── {$row['label']} ({$row['speaker']} | {$row['condition']}) ───");
            $this->line("  Expected ({$row['expected_lang']}): {$row['expected']}");
            $this->line("  Actual   ({$row['detected_lang']}): {$row['actual']}");
        }

        $this->newLine();
        $this->line(sprintf(
            'Tokens: %d prompt + %d output | Estimated Paid-Tier Cost: $%.6f | Failures: %d',
            $promptTokens,
            $outputTokens,
            $estimatedUsd,
            $failures
        ));
    }

    /**
     * @param  array<int, array<string, string>>  $rows
     */
    private function writeMarkdownReport(
        string $path,
        array $rows,
        int $promptTokens,
        int $outputTokens,
    ): void {
        $estimatedUsd = ($promptTokens / 1_000_000) * 1.00 + ($outputTokens / 1_000_000) * 2.50;
        $lines = [
            '# FamilyTalk Phase 4A — STT Experiment Report',
            '',
            sprintf('- **Tokens**: %d prompt + %d output', $promptTokens, $outputTokens),
            sprintf('- **Estimated Paid-Tier Cost**: $%.6f', $estimatedUsd),
            '',
            '| Label | Speaker | Condition | Expected Lang | Detected Lang | Status | Expected Transcript | Actual Transcript |',
            '| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |',
        ];

        foreach ($rows as $r) {
            $lines[] = sprintf(
                '| %s | %s | %s | %s | %s | %s | %s | %s |',
                $r['label'],
                $r['speaker'],
                $r['condition'],
                $r['expected_lang'],
                $r['detected_lang'],
                $r['status'],
                str_replace('|', '\\|', $r['expected']),
                str_replace('|', '\\|', $r['actual']),
            );
        }

        file_put_contents($path, implode("\n", $lines)."\n");
    }
}
