<?php

namespace App\Game\Exceptions;

use Illuminate\Http\JsonResponse;

class NoFreeSpot extends \RuntimeException
{
    public function __construct()
    {
        parent::__construct('Could not find a free spot on the map. Please try again.');
    }

    public function render(): JsonResponse
    {
        return response()->json(['message' => $this->getMessage(), 'code' => 'no_free_spot'], 503);
    }
}
