<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\App;
use Symfony\Component\HttpFoundation\Response;

/**
 * Answers in the player's language: the app sends it in `Accept-Language`.
 * Any other language, or none, gets Arabic.
 */
class SetRequestLocale
{
    private const LOCALES = ['ar', 'en'];

    public function handle(Request $request, Closure $next): Response
    {
        App::setLocale($request->headers->has('Accept-Language')
            ? $request->getPreferredLanguage(self::LOCALES)
            : self::LOCALES[0]);

        return $next($request);
    }
}
