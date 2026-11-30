<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class LanguagePreferenceController extends Controller
{
    public function update(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'preferred_language' => ['required', 'string', Rule::in(['en', 'fil', 'hil'])],
        ]);

        $user = $request->user();
        $user->update([
            'preferred_language' => $validated['preferred_language'],
        ]);

        return response()->json([
            'user' => [
                'id' => $user->id,
                'name' => $user->name,
                'email' => $user->email,
                'preferred_language' => $user->preferred_language,
            ],
        ]);
    }
}
