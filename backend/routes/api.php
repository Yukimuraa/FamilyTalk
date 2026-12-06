<?php

use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\ConversationAssistantController;
use App\Http\Controllers\Api\ConversationController;
use App\Http\Controllers\Api\FamilyGroupController;
use App\Http\Controllers\Api\FriendController;
use App\Http\Controllers\Api\HealthController;
use App\Http\Controllers\Api\LanguagePreferenceController;
use App\Http\Controllers\Api\MessageActionController;
use App\Http\Controllers\Api\MessageController;
use App\Http\Controllers\Api\PresenceController;
use App\Http\Controllers\Api\TypingController;
use Illuminate\Support\Facades\Route;

Route::get('/health', HealthController::class);

Route::post('/register', [AuthController::class, 'register'])
    ->middleware('throttle:auth-register');
Route::post('/login', [AuthController::class, 'login'])
    ->middleware('throttle:auth-login');
Route::post('/forgot-password', [AuthController::class, 'forgotPassword'])
    ->middleware('throttle:password-forgot');
Route::post('/reset-password', [AuthController::class, 'resetPassword'])
    ->middleware('throttle:password-reset');
Route::post('/email/verify', [AuthController::class, 'verifyEmail'])
    ->middleware('throttle:email-verification');
Route::get('/email/verify/{id}/{hash}', fn () => response()->json(['message' => 'Use POST /api/email/verify.'], 405))
    ->name('verification.verify.signed');
Route::post('/email/verification-resend', [AuthController::class, 'resendVerification'])
    ->middleware('throttle:email-verification-resend');
Route::post('/email/verification-status', [AuthController::class, 'verificationStatus'])
    ->middleware('throttle:email-verification');

Route::middleware('auth:sanctum')->group(function () {
    Route::get('/user', [AuthController::class, 'user']);
    Route::patch('/user/language', [LanguagePreferenceController::class, 'update']);
    Route::patch('/user/profile', [AuthController::class, 'updateProfile']);
    Route::post('/user/avatar', [AuthController::class, 'uploadAvatar']);
    Route::delete('/user/avatar', [AuthController::class, 'deleteAvatar']);
    Route::get('/users/{user}/avatar', [AuthController::class, 'streamAvatar']);
    Route::middleware('throttle:email-change')->group(function () {
        Route::post('/user/email-change', [AuthController::class, 'requestEmailChange']);
        Route::post('/user/email-change/verify', [AuthController::class, 'verifyEmailChange']);
    });
    Route::post('/logout', [AuthController::class, 'logout']);

    Route::get('/users/search', [FriendController::class, 'searchUsers'])
        ->middleware('throttle:user-search');
    Route::get('/friend-requests', [FriendController::class, 'index']);
    Route::post('/friend-requests', [FriendController::class, 'store'])
        ->middleware('throttle:friend-request-send');
    Route::post('/friend-requests/{friendRequest}/accept', [FriendController::class, 'accept']);
    Route::post('/friend-requests/{friendRequest}/decline', [FriendController::class, 'decline']);
    Route::post('/friend-requests/{friendRequest}/cancel', [FriendController::class, 'cancel']);

    Route::get('/friends', [FriendController::class, 'friends']);
    Route::delete('/friends/{user}', [FriendController::class, 'removeFriend'])
        ->middleware('throttle:friend-manage');
    Route::get('/blocks', [FriendController::class, 'blockedUsers']);
    Route::post('/blocks', [FriendController::class, 'blockUser'])
        ->middleware('throttle:friend-manage');
    Route::delete('/blocks/{user}', [FriendController::class, 'unblockUser'])
        ->middleware('throttle:friend-manage');

    Route::post('/presence/heartbeat', [PresenceController::class, 'heartbeat'])
        ->middleware('throttle:presence-heartbeat');
    Route::post('/presence/offline', [PresenceController::class, 'offline'])
        ->middleware('throttle:presence-heartbeat');
    Route::get('/presence/friends', [PresenceController::class, 'friendsPresence'])
        ->middleware('throttle:presence-read');
    Route::patch('/user/presence-preference', [PresenceController::class, 'updatePreference']);

    Route::get('/family-groups', [FamilyGroupController::class, 'index']);
    Route::post('/family-groups', [FamilyGroupController::class, 'store']);
    Route::post('/family-groups/join', [FamilyGroupController::class, 'join'])
        ->middleware('throttle:family-group-join');
    Route::get('/family-groups/{familyGroup}', [FamilyGroupController::class, 'show']);
    Route::patch('/family-groups/{familyGroup}', [FamilyGroupController::class, 'update']);
    Route::post('/family-groups/{familyGroup}/avatar', [FamilyGroupController::class, 'uploadAvatar']);
    Route::delete('/family-groups/{familyGroup}/avatar', [FamilyGroupController::class, 'deleteAvatar']);
    Route::get('/family-groups/{familyGroup}/avatar', [FamilyGroupController::class, 'streamAvatar']);
    Route::post('/family-groups/{familyGroup}/conversation', [ConversationController::class, 'storeForGroup']);

    Route::get('/conversations', [ConversationController::class, 'index']);
    Route::post('/conversations/{conversation}/read', [ConversationController::class, 'markAsRead']);
    Route::get('/conversations/{conversation}/messages', [MessageController::class, 'index']);
    Route::get('/conversations/{conversation}/messages/sync', [MessageController::class, 'sync']);
    Route::get('/conversations/{conversation}/typing', [TypingController::class, 'index'])
        ->middleware('throttle:typing-read');
    Route::post('/conversations/{conversation}/typing', [TypingController::class, 'store'])
        ->middleware('throttle:typing-update');
    Route::post('/conversations/{conversation}/messages', [MessageController::class, 'store']);
    Route::post('/conversations/{conversation}/voice-messages', [MessageController::class, 'storeVoice']);
    Route::post('/conversations/{conversation}/image-messages', [MessageController::class, 'storeImage']);
    Route::get('/messages/{message}/audio', [MessageController::class, 'streamAudio']);
    Route::get('/messages/{message}/image', [MessageController::class, 'streamImage']);
    Route::post('/messages/{message}/retry-processing', [MessageController::class, 'retryProcessing']);

    Route::post('/messages/{message}/pin', [MessageActionController::class, 'pin']);
    Route::delete('/messages/{message}/pin', [MessageActionController::class, 'unpin']);
    Route::delete('/messages/{message}', [MessageActionController::class, 'destroy']);
    Route::post('/messages/{message}/unsend', [MessageActionController::class, 'unsend']);
    Route::post('/messages/{message}/forward', [MessageActionController::class, 'forward']);
    Route::post('/messages/{message}/report', [MessageActionController::class, 'report']);
    Route::post('/messages/{message}/reminders', [MessageActionController::class, 'storeReminder']);
    Route::put('/messages/{message}/reaction', [MessageActionController::class, 'toggleReaction']);

    Route::middleware('throttle:30,1')->group(function () {
        Route::post('/messages/{message}/assistant/explain', [ConversationAssistantController::class, 'explain']);
        Route::post('/messages/{message}/assistant/suggest-replies', [ConversationAssistantController::class, 'suggestReplies']);
        Route::post('/conversations/{conversation}/assistant/rewrite', [ConversationAssistantController::class, 'rewrite']);
    });
});
