<?php

namespace App\Http\Requests\Api;

use App\Game\Config\GameConfig;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;
use Illuminate\Validation\Rules\Password;

class RegisterRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'name' => ['required', 'string', 'min:3', 'max:20', 'unique:users,name'],
            'email' => ['required', 'string', 'email', 'max:255', 'unique:users,email'],
            'password' => ['required', 'string', Password::min(8)],
            'city_name' => ['nullable', 'string', 'min:2', 'max:40'],
            'device_name' => ['required', 'string', 'max:100'],
            'device_id' => [
                Rule::requiredIf((bool) GameConfig::antiCheatConfig()['device_id_required']),
                'nullable',
                'string',
                'max:128',
            ],
        ];
    }
}
