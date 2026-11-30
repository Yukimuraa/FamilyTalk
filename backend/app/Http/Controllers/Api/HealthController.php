<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\DB;
use Throwable;

class HealthController extends Controller
{
    public function __invoke(): JsonResponse
    {
        $databaseStatus = 'connected';

        try {
            DB::connection()->getPdo();
        } catch (Throwable) {
            $databaseStatus = 'disconnected';
        }

        return response()->json([
            'status' => 'ok',
            'service' => 'familytalk-api',
            'version' => '1.0.0',
            'database' => $databaseStatus,
            'timestamp' => now()->toIso8601String(),
        ]);
    }
}
