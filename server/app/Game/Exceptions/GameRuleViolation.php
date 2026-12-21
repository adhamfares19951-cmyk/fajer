<?php

namespace App\Game\Exceptions;

use Illuminate\Http\JsonResponse;

/**
 * A player action that the game rules refuse (not enough wheat, builder busy, ...).
 * The app shows a sentence for `code`; `message` is for logs and developers.
 */
class GameRuleViolation extends \RuntimeException
{
    public function __construct(public readonly string $errorCode, string $message)
    {
        parent::__construct($message);
    }

    public function render(): JsonResponse
    {
        return response()->json(['message' => $this->getMessage(), 'code' => $this->errorCode], 422);
    }
}
