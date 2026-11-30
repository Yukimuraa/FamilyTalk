# FamilyTalk — Development Roadmap

## Phase 1: Foundation & Onboarding (Completed)
- Monorepo structure (`mobile/`, `backend/`, `docs/`).
- Design system tokens (warm palette, Manrope/Inter typography, reusable widgets).
- `go_router` navigation and Phase 1 screens (Welcome, Login, Registration, Language Selection, Home placeholder).
- Laravel 13 API foundation with Sanctum authentication, `GET /api/health`, and `preferred_language` persistence.

## Phase 2: Family Circles & Text Messaging (Planned)
- Family circle creation and invite codes.
- Real-time or polling-based 1:1 and family group text conversations.
- Message delivery and read states.

## Phase 3: Translation & Language Assistance (Planned)
- Server-side translation pipeline between English, Filipino/Tagalog, and Hiligaynon/Ilonggo.
- Original + translated message dual display with language indicators.
- Optional AI-assisted phrasing suggestions kept strictly behind backend APIs.

## Phase 4: Voice Notes & Notifications (Planned)
- Audio recording, compression, and playback in Flutter.
- Voice-to-text transcription and translated captions.
- Push notifications (FCM / APNs) for new family messages.
