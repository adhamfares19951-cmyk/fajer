<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\AntiCheatService;
use App\Game\Services\CityFoundingService;
use App\Game\Services\ContentModerationService;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\LoginRequest;
use App\Http\Requests\Api\RegisterRequest;
use App\Http\Resources\CityResource;
use App\Http\Resources\UserResource;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;

class AuthController extends Controller
{
    public function register(
        RegisterRequest $request,
        CityFoundingService $founding,
        AntiCheatService $antiCheat,
        ContentModerationService $moderation,
    ): JsonResponse {
        $data = $request->validated();
        $deviceId = $data['device_id'] ?? null;

        // UGC profanity/impersonation check on player name and city name.
        $moderation->assertClean($data['name'], 'name');
        $moderation->assertClean($data['city_name'] ?? null, 'city_name');

        // Enforced strictly by device_id — NEVER by IP address (CLAUDE.md §19c).
        $user = $antiCheat->registerOnDevice($deviceId, function () use ($data, $founding, $deviceId, $request) {
            $user = User::create([
                'name' => $data['name'],
                'email' => $data['email'],
                'password' => $data['password'],
                'device_id' => $deviceId,
                'last_ip' => $request->ip(),
            ]);

            DB::table('users')->where('id', $user->id)->update(['last_active_at' => now()]);

            $founding->found($user, $data['city_name'] ?? $data['name']);

            return $user;
        });

        return $this->tokenResponse($user, $data['device_name'], 201);
    }

    public function login(LoginRequest $request, AntiCheatService $antiCheat): JsonResponse
    {
        $data = $request->validated();
        $user = User::where('email', $data['email'])->first();

        if (! $user || ! Hash::check($data['password'], $user->password)) {
            throw ValidationException::withMessages([
                'email' => [__('auth.failed')],
            ]);
        }

        $antiCheat->recordAuthActivity($user, $data['device_id'] ?? null, $request->ip());
        try {
            DB::table('users')->where('id', $user->id)->update(['last_active_at' => now()]);
        } catch (\Throwable $e) {
            report($e);
        }

        return $this->tokenResponse($user, $data['device_name']);
    }

    public function logout(Request $request): Response
    {
        $request->user()->currentAccessToken()->delete();

        return response()->noContent();
    }

    public function me(Request $request): UserResource
    {
        return new UserResource($request->user()->load('wallet'));
    }

    private function tokenResponse(User $user, string $deviceName, int $status = 200): JsonResponse
    {
        $token = $user->createToken($deviceName)->plainTextToken;
        $user->load('wallet');
        $city = $user->currentCity()?->load(['buildings', 'kingdom']);

        return response()->json([
            'token' => $token,
            'user' => new UserResource($user),
            'city' => $city ? new CityResource($city) : null,
        ], $status);
    }
}
