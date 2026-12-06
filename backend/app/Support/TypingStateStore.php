<?php

namespace App\Support;

use App\Models\Conversation;
use App\Models\User;
use Illuminate\Support\Facades\Cache;

class TypingStateStore
{
    public const EXPIRATION_SECONDS = 5;
    private const CACHE_TTL_SECONDS = 15;

    public static function markTyping(Conversation $conversation, User $user): void
    {
        $key = self::cacheKey($conversation->id);
        $nowMs = self::nowMs();
        $expiresAtMs = $nowMs + (self::EXPIRATION_SECONDS * 1000);

        $entries = self::pruneExpired(self::readEntries($key), $nowMs);
        $entries[(int) $user->id] = [
            'id' => (int) $user->id,
            'name' => (string) $user->name,
            'expires_at' => $expiresAtMs,
        ];

        Cache::put($key, $entries, now()->addSeconds(self::CACHE_TTL_SECONDS));
    }

    public static function clearTyping(int $conversationId, int $userId): void
    {
        $key = self::cacheKey($conversationId);
        $entries = self::readEntries($key);
        if (! isset($entries[$userId])) {
            return;
        }

        unset($entries[$userId]);
        $entries = self::pruneExpired($entries, self::nowMs());

        if (empty($entries)) {
            Cache::forget($key);
        } else {
            Cache::put($key, $entries, now()->addSeconds(self::CACHE_TTL_SECONDS));
        }
    }

    /**
     * @param  array<int, int>  $excludedUserIds
     * @return array<int, array{id: int, name: string}>
     */
    public static function getTypingParticipants(
        int $conversationId,
        int $viewerId,
        array $excludedUserIds = [],
    ): array {
        $key = self::cacheKey($conversationId);
        $raw = self::readEntries($key);
        if (empty($raw)) {
            return [];
        }

        $nowMs = self::nowMs();
        $active = self::pruneExpired($raw, $nowMs);

        if (count($active) !== count($raw)) {
            if (empty($active)) {
                Cache::forget($key);
            } else {
                Cache::put($key, $active, now()->addSeconds(self::CACHE_TTL_SECONDS));
            }
        }

        $excludedLookup = array_flip(array_merge([$viewerId], $excludedUserIds));
        $result = [];

        foreach ($active as $entry) {
            $id = (int) ($entry['id'] ?? 0);
            if ($id <= 0 || isset($excludedLookup[$id])) {
                continue;
            }
            $result[] = [
                'id' => $id,
                'name' => (string) ($entry['name'] ?? ''),
            ];
        }

        return $result;
    }

    private static function cacheKey(int $conversationId): string
    {
        return "conversation:{$conversationId}:typing";
    }

    /**
     * @return array<int, array{id: int, name: string, expires_at: int}>
     */
    private static function readEntries(string $key): array
    {
        $stored = Cache::get($key);

        return is_array($stored) ? $stored : [];
    }

    /**
     * @param  array<int, array<string, mixed>>  $entries
     * @return array<int, array{id: int, name: string, expires_at: int}>
     */
    private static function pruneExpired(array $entries, int $nowMs): array
    {
        $fresh = [];
        foreach ($entries as $userId => $entry) {
            if (! is_array($entry)) {
                continue;
            }
            $expiresAt = (int) ($entry['expires_at'] ?? 0);
            if ($expiresAt > $nowMs) {
                $fresh[(int) $userId] = [
                    'id' => (int) ($entry['id'] ?? $userId),
                    'name' => (string) ($entry['name'] ?? ''),
                    'expires_at' => $expiresAt,
                ];
            }
        }

        return $fresh;
    }

    private static function nowMs(): int
    {
        return (int) round(now()->getPreciseTimestamp(3));
    }
}
