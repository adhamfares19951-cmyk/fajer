<?php

namespace App\Http\Requests;

use App\Game\Config\GameConfig;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class BuildRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'type' => ['required', 'string', Rule::in(GameConfig::buildingTypes())],
            'plot' => ['nullable', 'integer', 'min:1'],
        ];
    }
}
