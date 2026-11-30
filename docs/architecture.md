# FamilyTalk — Architecture

## Overview
FamilyTalk uses a decoupled client-server architecture:
- **Mobile (`mobile/`)**: Flutter (Dart) application targeting Android and iOS.
- **Backend (`backend/`)**: Laravel REST API backed by MySQL and authenticated via Laravel Sanctum personal access tokens.

## Mobile Architecture
The Flutter app follows a feature-oriented structure under `mobile/lib/`:

```text
lib/
  main.dart
  app/
    app.dart                  # MaterialApp.router root widget
    app_state.dart            # ChangeNotifier holding auth session & language state
  core/
    constants/
      api_constants.dart      # API base URL (--dart-define=API_BASE_URL)
      app_languages.dart      # Supported language definitions (en, fil, hil)
    routing/
      app_router.dart         # go_router route configuration
    services/
      api_client.dart         # HTTP client with timeout & structured error parsing
    theme/
      app_colors.dart         # Design system color tokens
      app_spacing.dart        # Spacing & corner radius tokens
      app_typography.dart     # Manrope (headings) & Inter (body) typography
      app_theme.dart          # Material 3 ThemeData
    widgets/
      ft_button.dart          # Reusable primary/secondary/text button
      ft_card.dart            # Subtle bordered card & status banner
      ft_text_field.dart      # Bordered form field
      ft_wordmark.dart        # Wordmark & responsive container
  features/
    onboarding/presentation/welcome_screen.dart
    authentication/
      data/auth_repository.dart
      presentation/login_screen.dart
      presentation/register_screen.dart
    language_selection/presentation/language_selection_screen.dart
    home/presentation/home_screen.dart
```

### Design Tokens
- Background: `#FAF9F6`
- Primary Text: `#242424`
- Primary Accent: `#557C9E`
- Secondary Accent: `#A5B5A0`
- Surface: `#F0EFEA`
- White: `#FFFFFF`

## Backend Architecture
- **API Routes (`backend/routes/api.php`)**:
  - `GET /api/health` → `HealthController`
  - `POST /api/register` → `AuthController@register`
  - `POST /api/login` → `AuthController@login`
  - `GET /api/user` (`auth:sanctum`) → `AuthController@user`
  - `PATCH /api/user/language` (`auth:sanctum`) → `LanguagePreferenceController@update`
  - `POST /api/logout` (`auth:sanctum`) → `AuthController@logout`
- **Database**:
  - `users` table extended with `preferred_language` (`string(10)`, default `'en'`).
  - `personal_access_tokens` table managed by Laravel Sanctum.

## Extensibility for Future Phases
- `AppState` and `ApiClient` are structured so future repositories (conversations, messages, audio uploads, translation settings) can be added under `lib/features/<feature>/` without refactoring navigation or theming.
- Laravel API routes are grouped cleanly under `auth:sanctum` for future family group, messaging, translation, and notification endpoints.
