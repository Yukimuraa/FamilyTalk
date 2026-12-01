<?php

namespace Tests\Feature;

use App\Models\FamilyGroup;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ApiPhaseTwoTest extends TestCase
{
    use RefreshDatabase;

    /**
     * @return array<string, string>
     */
    private function authHeaders(string $token): array
    {
        $this->app['auth']->forgetGuards();

        return ['Authorization' => "Bearer $token"];
    }

    public function test_authenticated_user_can_create_family_group_with_unique_code_and_conversation(): void
    {
        $owner = User::factory()->create(['name' => 'Elena Cruz', 'preferred_language' => 'hil']);
        $token = $owner->createToken('test')->plainTextToken;

        $first = $this->postJson('/api/family-groups', [
            'name' => 'Cruz Family',
        ], $this->authHeaders($token));

        $first->assertCreated()
            ->assertJsonStructure([
                'family_group' => [
                    'id',
                    'name',
                    'owner_id',
                    'invitation_code',
                    'role',
                    'members_count',
                    'conversation_id',
                ],
            ])
            ->assertJsonPath('family_group.owner_id', $owner->id)
            ->assertJsonPath('family_group.role', 'owner')
            ->assertJsonPath('family_group.members_count', 1);

        $second = $this->postJson('/api/family-groups', [
            'name' => 'Santos Family',
        ], $this->authHeaders($token));

        $second->assertCreated();
        $this->assertNotEquals(
            $first->json('family_group.invitation_code'),
            $second->json('family_group.invitation_code')
        );

        $groupId = $first->json('family_group.id');
        $duplicateConv = $this->postJson("/api/family-groups/$groupId/conversation", [], $this->authHeaders($token));
        $duplicateConv->assertOk()
            ->assertJsonPath('conversation.id', $first->json('family_group.conversation_id'));
    }

    public function test_user_can_join_group_with_valid_code_and_cannot_join_twice_or_with_invalid_code(): void
    {
        $owner = User::factory()->create(['name' => 'Owner']);
        $member = User::factory()->create(['name' => 'Marco', 'preferred_language' => 'en']);

        $ownerToken = $owner->createToken('owner')->plainTextToken;
        $memberToken = $member->createToken('member')->plainTextToken;

        $create = $this->postJson('/api/family-groups', [
            'name' => 'Bacolod Home',
        ], $this->authHeaders($ownerToken));
        $code = $create->json('family_group.invitation_code');

        $invalid = $this->postJson('/api/family-groups/join', [
            'invitation_code' => 'XXXX-9999',
        ], $this->authHeaders($memberToken));
        $invalid->assertUnprocessable();

        $join = $this->postJson('/api/family-groups/join', [
            'invitation_code' => strtolower($code),
        ], $this->authHeaders($memberToken));
        $join->assertOk()
            ->assertJsonPath('family_group.role', 'member')
            ->assertJsonPath('family_group.members_count', 2);

        $duplicate = $this->postJson('/api/family-groups/join', [
            'invitation_code' => $code,
        ], $this->authHeaders($memberToken));
        $duplicate->assertStatus(409);

        $groupId = $create->json('family_group.id');
        $details = $this->getJson("/api/family-groups/$groupId", $this->authHeaders($memberToken));
        $details->assertOk()
            ->assertJsonCount(2, 'family_group.members');
    }

    public function test_non_members_cannot_access_family_groups_or_conversations(): void
    {
        $owner = User::factory()->create(['name' => 'Owner']);
        $outsider = User::factory()->create(['name' => 'Outsider']);

        $ownerToken = $owner->createToken('owner')->plainTextToken;
        $outsiderToken = $outsider->createToken('outsider')->plainTextToken;

        $create = $this->postJson('/api/family-groups', [
            'name' => 'Private Circle',
        ], $this->authHeaders($ownerToken));

        $groupId = $create->json('family_group.id');
        $conversationId = $create->json('family_group.conversation_id');

        $this->getJson("/api/family-groups/$groupId", $this->authHeaders($outsiderToken))
            ->assertForbidden();

        $this->getJson("/api/conversations/$conversationId/messages", $this->authHeaders($outsiderToken))
            ->assertForbidden();

        $this->postJson("/api/conversations/$conversationId/messages", [
            'body' => 'Trying to intrude',
        ], $this->authHeaders($outsiderToken))->assertForbidden();
    }

    public function test_members_can_send_and_paginate_messages_with_authenticated_sender(): void
    {
        $owner = User::factory()->create(['name' => 'Lola Rosa', 'preferred_language' => 'hil']);
        $member = User::factory()->create(['name' => 'Kevin', 'preferred_language' => 'en']);

        $ownerToken = $owner->createToken('owner')->plainTextToken;
        $memberToken = $member->createToken('member')->plainTextToken;

        $create = $this->postJson('/api/family-groups', [
            'name' => 'Iloilo to Seattle',
        ], $this->authHeaders($ownerToken));

        $code = $create->json('family_group.invitation_code');
        $conversationId = $create->json('family_group.conversation_id');

        $this->postJson('/api/family-groups/join', [
            'invitation_code' => $code,
        ], $this->authHeaders($memberToken))->assertOk();

        $this->postJson("/api/conversations/$conversationId/messages", [
            'body' => '   ',
        ], $this->authHeaders($memberToken))->assertUnprocessable();

        $sent1 = $this->postJson("/api/conversations/$conversationId/messages", [
            'body' => 'Maayong aga Lola!',
            'sender_id' => $owner->id, // Must be ignored; authenticated user is Kevin.
        ], $this->authHeaders($memberToken));

        $sent1->assertCreated()
            ->assertJsonPath('message.sender.id', $member->id)
            ->assertJsonPath('message.sender.name', 'Kevin')
            ->assertJsonPath('message.body', 'Maayong aga Lola!');

        $this->postJson("/api/conversations/$conversationId/messages", [
            'body' => 'Maayong aga man, Kevin!',
        ], $this->authHeaders($ownerToken))->assertCreated();

        $this->postJson("/api/conversations/$conversationId/messages", [
            'body' => 'Kumusta kamo dira?',
        ], $this->authHeaders($ownerToken))->assertCreated();

        $page1 = $this->getJson("/api/conversations/$conversationId/messages?page=1&per_page=2", $this->authHeaders($memberToken));
        $page1->assertOk()
            ->assertJsonCount(2, 'messages')
            ->assertJsonPath('meta.has_more', true)
            ->assertJsonPath('messages.0.body', 'Maayong aga man, Kevin!')
            ->assertJsonPath('messages.1.body', 'Kumusta kamo dira?');

        $page2 = $this->getJson("/api/conversations/$conversationId/messages?page=2&per_page=2", $this->authHeaders($memberToken));
        $page2->assertOk()
            ->assertJsonCount(1, 'messages')
            ->assertJsonPath('meta.has_more', false)
            ->assertJsonPath('messages.0.body', 'Maayong aga Lola!');

        $conversations = $this->getJson('/api/conversations', $this->authHeaders($memberToken));
        $conversations->assertOk()
            ->assertJsonCount(1, 'conversations')
            ->assertJsonPath('conversations.0.latest_message.body', 'Kumusta kamo dira?')
            ->assertJsonPath('conversations.0.latest_message.sender.name', 'Lola Rosa');
    }
}
