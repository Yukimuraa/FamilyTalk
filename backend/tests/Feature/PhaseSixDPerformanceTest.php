<?php

namespace Tests\Feature;

use App\Models\Message;
use App\Models\MessageDeletion;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class PhaseSixDPerformanceTest extends TestCase
{
    use RefreshDatabase;

    public function test_conversations_index_uses_constant_queries_and_preserves_deletions_pins_and_unsent_masking(): void
    {
        $user = User::factory()->create(['name' => 'Elena']);
        $other = User::factory()->create(['name' => 'Marco']);
        $token = $user->createToken('test')->plainTextToken;

        $conversationIds = [];
        for ($i = 1; $i <= 6; $i++) {
            $group = $this->withHeaders(['Authorization' => "Bearer $token"])
                ->postJson('/api/family-groups', ['name' => "Group $i"])
                ->assertCreated();
            $convId = (int) $group->json('family_group.conversation_id');
            $conversationIds[] = $convId;

            $first = Message::create([
                'conversation_id' => $convId,
                'sender_id' => $other->id,
                'type' => 'text',
                'body' => "Visible message $i",
                'pinned_at' => $i <= 3 ? now() : null,
                'pinned_by_id' => $i <= 3 ? $user->id : null,
            ]);

            if ($i === 1) {
                $deleted = Message::create([
                    'conversation_id' => $convId,
                    'sender_id' => $other->id,
                    'type' => 'text',
                    'body' => 'Deleted for Elena',
                ]);
                MessageDeletion::create([
                    'message_id' => $deleted->id,
                    'user_id' => $user->id,
                ]);
            }

            if ($i === 2) {
                Message::create([
                    'conversation_id' => $convId,
                    'sender_id' => $other->id,
                    'type' => 'text',
                    'body' => null,
                    'unsent_at' => now(),
                ]);
            }

            $first->conversation()->update(['last_message_at' => now()->addSeconds($i)]);
        }

        DB::flushQueryLog();
        DB::enableQueryLog();

        $res = $this->withHeaders(['Authorization' => "Bearer $token"])
            ->getJson('/api/conversations')
            ->assertOk();

        $queryCount = count(DB::getQueryLog());
        DB::disableQueryLog();

        // Constant query count (4-5 queries) regardless of N=6 conversations
        $this->assertLessThanOrEqual(6, $queryCount);
        $res->assertJsonCount(6, 'conversations');

        $byId = collect($res->json('conversations'))->keyBy('id');

        // Conversation 1 skips deleted-for-Elena message and shows Visible message 1 + 1 pin
        $c1 = $byId->get($conversationIds[0]);
        $this->assertSame('Visible message 1', $c1['latest_message']['body']);
        $this->assertSame(1, $c1['pinned_messages_count']);

        // Conversation 2 masks unsent latest message
        $c2 = $byId->get($conversationIds[1]);
        $this->assertTrue($c2['latest_message']['is_unsent']);
        $this->assertSame('This message was unsent.', $c2['latest_message']['body']);
        $this->assertSame(1, $c2['pinned_messages_count']);

        // Conversation 6 has 0 pins and Visible message 6
        $c6 = $byId->get($conversationIds[5]);
        $this->assertSame(0, $c6['pinned_messages_count']);
        $this->assertSame('Visible message 6', $c6['latest_message']['body']);
    }
}
