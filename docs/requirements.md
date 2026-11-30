# FamilyTalk — Phase 1 Requirements

## Product Goal
Build a warm, human-centered personal family communication app for Android and iOS bridging family members in the Philippines and the United States across:
- **English** (`en`)
- **Filipino / Tagalog** (`fil`)
- **Hiligaynon / Ilonggo** (`hil`)

## Phase 1 Scope

### Mobile (Flutter)
1. **Welcome / Onboarding**: Wordmark, tagline (*"Closer, in every language."*), brief explanation, **Get Started** action, and **Sign in** link.
2. **Login**: Email and password inputs, show/hide password toggle, Remember me option, Forgot password placeholder, form validation, API error handling, and link to registration.
3. **Registration**: Full name, email, password, confirm password, validation, Terms & Privacy acknowledgement, and Create account action.
4. **Language Selection**: Support for English, Filipino / Tagalog, and Hiligaynon / Ilonggo with clear active selection state and explanation that language settings can be changed later.
5. **Main App Placeholder**: Friendly welcome state, preferred language quick access, and an honest empty conversation state with no fake messages or fake family members.

### Backend (Laravel)
1. Clean API routing structure in `routes/api.php`.
2. `GET /api/health` endpoint reporting service status and database connectivity.
3. Laravel Sanctum token authentication (`POST /api/register`, `POST /api/login`, `POST /api/logout`, `GET /api/user`).
4. User `preferred_language` persistence (`PATCH /api/user/language`).
5. MySQL-ready configuration with secrets excluded from Git.

## Out of Scope for Phase 1
- Real-time messaging and family circles
- Voice/audio recording
- Automated translation and AI assistance
- Push notifications
- Password reset email delivery
