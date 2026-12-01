# FamilyTalk — Requirements (Phase 1 & Phase 2)

## Product Goal
Build a warm, human-centered personal family communication app bridging family members in the Philippines and the United States across:
- **English** (`en`)
- **Filipino / Tagalog** (`fil`)
- **Hiligaynon / Ilonggo** (`hil`)

## Phase 1 Scope (Completed)
- Welcome / Onboarding, Login, Registration, Language Selection, and Sanctum token authentication.

## Phase 2 Scope: Family Conversations (Completed)

### 1. Family Group Management
- Create a private family group (`owner` role assigned to creator).
- Generate a unique, difficult-to-guess invitation code (`XXXX-XXXX`).
- Join an existing family group using a validated invitation code.
- Prevent duplicate memberships and unauthorized group access.
- View family group details and member list with preferred languages.

### 2. Conversations
- One group conversation automatically linked per family group (duplicate conversations prevented by unique DB constraint and controller guard).
- Conversations list (`Messages`) showing conversation name, member count, latest message preview, sender name, timestamp, and empty state.
- Strict participant-only authorization via Laravel policies.

### 3. Text Messaging
- Send text messages (validated for non-empty content and max 2000 characters).
- Retrieve paginated conversation message history (`page`, `per_page`).
- Display sender name, timestamp, and distinct visual alignment for current user vs other members.
- Manual refresh and "Load older messages" pagination.

## Out of Scope (Planned for Future Phases)
- Automated translation and AI assistance
- Voice note recording and playback
- Push notifications
- WebSocket real-time push
