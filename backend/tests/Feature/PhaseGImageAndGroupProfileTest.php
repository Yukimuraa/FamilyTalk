<?php

namespace Tests\Feature;

use App\Models\Conversation;
use App\Models\FamilyGroup;
use App\Models\FamilyGroupMember;
use App\Models\Message;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class PhaseGImageAndGroupProfileTest extends TestCase
{
    use RefreshDatabase;

    private const PNG_1X1_BASE64 = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

    private function fakePng(string $name = 'photo.png'): UploadedFile
    {
        return UploadedFile::fake()->createWithContent(
            $name,
            base64_decode(self::PNG_1X1_BASE64)
        );
    }

    private function createGroupWithMembers(): array
    {
        $owner = User::factory()->create(['preferred_language' => 'en']);
        $member = User::factory()->create(['preferred_language' => 'fil']);
        $outsider = User::factory()->create(['preferred_language' => 'en']);

        $group = FamilyGroup::create([
            'name' => 'Original Family',
            'owner_id' => $owner->id,
            'invitation_code' => 'FAM1-2345',
        ]);

        FamilyGroupMember::create([
            'family_group_id' => $group->id,
            'user_id' => $owner->id,
            'role' => 'owner',
            'joined_at' => now(),
        ]);

        FamilyGroupMember::create([
            'family_group_id' => $group->id,
            'user_id' => $member->id,
            'role' => 'member',
            'joined_at' => now(),
        ]);

        $conversation = Conversation::create([
            'family_group_id' => $group->id,
            'name' => $group->name,
        ]);

        return [$owner, $member, $outsider, $group, $conversation];
    }

    public function test_member_can_send_and_stream_image_message_while_outsider_is_blocked(): void
    {
        Storage::fake('local');
        [$owner, $member, $outsider, $group, $conversation] = $this->createGroupWithMembers();

        $upload = $this->actingAs($owner)
            ->post("/api/conversations/{$conversation->id}/image-messages", [
                'image' => $this->fakePng('family.png'),
            ]);

        $upload->assertCreated()
            ->assertJsonPath('message.type', 'image')
            ->assertJsonPath('message.image.mime_type', 'image/png');

        $messageId = $upload->json('message.id');
        $message = Message::findOrFail($messageId);
        $this->assertNotNull($message->image_path);
        Storage::disk('local')->assertExists($message->image_path);

        $this->actingAs($member)
            ->get("/api/messages/{$messageId}/image")
            ->assertOk()
            ->assertHeader('Content-Type', 'image/png');

        $this->actingAs($outsider)
            ->post("/api/conversations/{$conversation->id}/image-messages", [
                'image' => $this->fakePng('hack.png'),
            ])
            ->assertForbidden();

        $this->actingAs($outsider)
            ->get("/api/messages/{$messageId}/image")
            ->assertForbidden();
    }

    public function test_invalid_image_mime_is_rejected(): void
    {
        Storage::fake('local');
        [$owner, $member, $outsider, $group, $conversation] = $this->createGroupWithMembers();

        $badFile = UploadedFile::fake()->createWithContent('notes.txt', 'hello world');

        $this->actingAs($owner)
            ->postJson("/api/conversations/{$conversation->id}/image-messages", [
                'image' => $badFile,
            ])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['image']);
    }

    public function test_image_message_supports_reply_forward_pin_react_and_unsend_cleanup(): void
    {
        Storage::fake('local');
        [$owner, $member, $outsider, $group, $conversation] = $this->createGroupWithMembers();

        $destGroup = FamilyGroup::create([
            'name' => 'Second Group',
            'owner_id' => $owner->id,
            'invitation_code' => 'SEC1-2345',
        ]);
        FamilyGroupMember::create([
            'family_group_id' => $destGroup->id,
            'user_id' => $owner->id,
            'role' => 'owner',
            'joined_at' => now(),
        ]);
        $destConversation = Conversation::create([
            'family_group_id' => $destGroup->id,
            'name' => $destGroup->name,
        ]);

        $upload = $this->actingAs($owner)
            ->post("/api/conversations/{$conversation->id}/image-messages", [
                'image' => $this->fakePng('photo.png'),
            ]);
        $upload->assertCreated();
        $messageId = $upload->json('message.id');
        $originalPath = Message::findOrFail($messageId)->image_path;

        // Reply to image message
        $reply = $this->actingAs($member)
            ->postJson("/api/conversations/{$conversation->id}/messages", [
                'body' => 'Nice photo!',
                'reply_to_message_id' => $messageId,
            ]);
        $reply->assertCreated()
            ->assertJsonPath('message.reply_to.type', 'image')
            ->assertJsonPath('message.reply_to.preview', 'Photo');

        // Pin and react
        $this->actingAs($owner)->postJson("/api/messages/{$messageId}/pin")->assertOk();
        $this->actingAs($member)->putJson("/api/messages/{$messageId}/reaction", ['emoji' => '❤️'])->assertOk();

        // Forward image message
        $forward = $this->actingAs($owner)->postJson("/api/messages/{$messageId}/forward", [
            'destination_conversation_id' => $destConversation->id,
        ]);
        $forward->assertCreated()
            ->assertJsonPath('message.type', 'image');
        $forwardedId = $forward->json('message.id');
        $forwardedPath = Message::findOrFail($forwardedId)->image_path;
        $this->assertNotEquals($originalPath, $forwardedPath);
        Storage::disk('local')->assertExists($forwardedPath);

        // Unsend deletes original image from storage and hides image stream
        $this->actingAs($owner)->postJson("/api/messages/{$messageId}/unsend")
            ->assertOk()
            ->assertJsonPath('message.is_unsent', true)
            ->assertJsonPath('message.image', null);

        Storage::disk('local')->assertMissing($originalPath);
        $this->actingAs($member)->get("/api/messages/{$messageId}/image")->assertNotFound();
    }

    public function test_authorized_owner_can_update_group_name_and_avatar_while_member_cannot(): void
    {
        Storage::fake('local');
        [$owner, $member, $outsider, $group, $conversation] = $this->createGroupWithMembers();

        // Regular member cannot update name or upload avatar
        $this->actingAs($member)
            ->patchJson("/api/family-groups/{$group->id}", ['name' => 'Hacked Name'])
            ->assertForbidden();

        $this->actingAs($member)
            ->postJson("/api/family-groups/{$group->id}/avatar", ['avatar' => $this->fakePng('group.png')])
            ->assertForbidden();

        // Owner updates name
        $this->actingAs($owner)
            ->patchJson("/api/family-groups/{$group->id}", ['name' => 'Damasing Home'])
            ->assertOk()
            ->assertJsonPath('family_group.name', 'Damasing Home');

        $this->assertSame('Damasing Home', $conversation->fresh()->name);

        // Owner uploads avatar
        $upload1 = $this->actingAs($owner)
            ->post("/api/family-groups/{$group->id}/avatar", ['avatar' => $this->fakePng('g1.png')]);
        $upload1->assertOk()
            ->assertJsonPath('family_group.avatar_url', "/family-groups/{$group->id}/avatar");
        $firstPath = $group->fresh()->avatar_path;
        Storage::disk('local')->assertExists($firstPath);

        // Member & owner can view avatar; outsider cannot
        $this->actingAs($member)
            ->get("/api/family-groups/{$group->id}/avatar")
            ->assertOk();
        $this->actingAs($outsider)
            ->get("/api/family-groups/{$group->id}/avatar")
            ->assertForbidden();

        // Conversation list reflects updated group name and avatar_url
        $this->actingAs($member)
            ->getJson('/api/conversations')
            ->assertOk()
            ->assertJsonPath('conversations.0.name', 'Damasing Home')
            ->assertJsonPath('conversations.0.family_group_name', 'Damasing Home')
            ->assertJsonPath('conversations.0.family_group_avatar_url', "/family-groups/{$group->id}/avatar");

        // Owner replaces avatar -> old file cleaned up
        $this->actingAs($owner)
            ->post("/api/family-groups/{$group->id}/avatar", ['avatar' => $this->fakePng('g2.png')])
            ->assertOk();
        $secondPath = $group->fresh()->avatar_path;
        $this->assertNotEquals($firstPath, $secondPath);
        Storage::disk('local')->assertMissing($firstPath);
        Storage::disk('local')->assertExists($secondPath);

        // Owner deletes avatar
        $this->actingAs($owner)
            ->deleteJson("/api/family-groups/{$group->id}/avatar")
            ->assertOk()
            ->assertJsonPath('family_group.avatar_url', null);
        Storage::disk('local')->assertMissing($secondPath);
    }
}
