<?php

namespace App\Http\Requests\Api;

use App\Game\Config\GameConfig;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class LoginRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'email' => ['required', 'string', 'email'],
            'password' => ['required', 'string'],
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
