<?php

namespace App\Services\AI;

use RuntimeException;

class ConversationAssistantException extends RuntimeException
{
    public function __construct(
        string $message,
        public readonly int $statusCode = 502,
    ) {
        parent::__construct($message);
    }
}
