<?php

namespace App\Game\Exceptions;

use Illuminate\Http\JsonResponse;

class NoKingdomAvailable extends \RuntimeException
{
    public function __construct()
    {
        parent::__construct('No kingdom is open for new players.');
    }

    public function render(): JsonResponse
    {
        return response()->json(['message' => $this->getMessage(), 'code' => 'no_kingdom'], 503);
    }
}
