# FamilyTalk — Architecture

## Overview
FamilyTalk uses a decoupled client-server architecture:
- **Frontend (`mobile/`)**: Flutter (Dart) targeting Android, iOS, and Chrome Web.
- **Backend (`backend/`)**: Laravel 13 REST API authenticated via Laravel Sanctum personal access tokens.

## Mobile Architecture (`mobile/lib/`)

```text
lib/
  main.dart
  app/
    app.dart                  # MaterialApp.router root widget
    app_state.dart            # ChangeNotifier coordinating auth, language, groups & conversations
  core/
    constants/
      api_constants.dart      # Configurable API_BASE_URL (127.0.0.1:8000 on Web, 10.0.2.2:8000 on Android)
      app_languages.dart      # Supported language definitions (en, fil, hil)
    routing/
      app_router.dart         # go_router routes for Phase 1 & Phase 2
    services/
      api_client.dart         # Web-safe HTTP client with timeout & structured error parsing
    theme/                    # Color, spacing, typography (Manrope/Inter), and Material 3 theme
    utils/
      date_formatters.dart    # Message & conversation timestamp formatting
    widgets/                  # Reusable FtButton, FtCard, FtBanner, FtTextField, FtWordmark
  features/
    onboarding/presentation/welcome_screen.dart
    authentication/
      data/auth_repository.dart
      presentation/login_screen.dart
      presentation/register_screen.dart
    language_selection/presentation/language_selection_screen.dart
    family_groups/
      data/family_group_models.dart
      data/family_group_repository.dart
      presentation/create_family_group_screen.dart
      presentation/join_family_group_screen.dart
      presentation/family_group_details_screen.dart
    conversations/
      data/conversation_models.dart
      data/conversation_repository.dart
      presentation/conversations_screen.dart
      presentation/chat_screen.dart
```

## Backend Architecture (`backend/`)

### Models & Relationships
- `User` ↔ `FamilyGroupMember` ↔ `FamilyGroup` (owner + members)
- `FamilyGroup` → `hasOne` `Conversation` (`family_group_id` unique)
- `Conversation` → `hasMany` `Message` (`sender_id` → `User`)

### Authorization Policies
- `FamilyGroupPolicy@view`: allows access only to group members.
- `ConversationPolicy@view` & `sendMessage`: allows access only to members of the conversation's family group.

### API Endpoints
- **Public**: `GET /api/health`, `POST /api/register`, `POST /api/login`
- **Authenticated (`auth:sanctum`)**:
  - `GET /api/user`, `PATCH /api/user/language`, `POST /api/logout`
  - `GET /api/family-groups`, `POST /api/family-groups`, `POST /api/family-groups/join`, `GET /api/family-groups/{familyGroup}`
  - `POST /api/family-groups/{familyGroup}/conversation`
  - `GET /api/conversations`
  - `GET /api/conversations/{conversation}/messages`, `POST /api/conversations/{conversation}/messages`
