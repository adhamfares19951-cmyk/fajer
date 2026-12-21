<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\CityFoundingService;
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
    public function register(RegisterRequest $request, CityFoundingService $founding): JsonResponse
    {
        $data = $request->validated();

        $user = DB::transaction(function () use ($data, $founding) {
            $user = User::create([
                'name' => $data['name'],
                'email' => $data['email'],
                'password' => $data['password'],
            ]);

            $founding->found($user, $data['city_name'] ?? $data['name']);

            return $user;
        });

        return $this->tokenResponse($user, $data['device_name'], 201);
    }

    public function login(LoginRequest $request): JsonResponse
    {
        $data = $request->validated();
        $user = User::where('email', $data['email'])->first();

        if (! $user || ! Hash::check($data['password'], $user->password)) {
            throw ValidationException::withMessages([
                'email' => [__('auth.failed')],
            ]);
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
