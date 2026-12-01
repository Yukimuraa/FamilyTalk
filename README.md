# FamilyTalk

**Closer, in every language.**

FamilyTalk is a personal family communication application for Android, iOS, and Web designed to help family members in the Philippines and the United States stay connected across **English**, **Filipino / Tagalog**, and **Hiligaynon / Ilonggo**.

> **Current Scope: Phase 2 (Family Conversations)**
> Phase 1 foundation & authentication + Phase 2 private family groups, invitation codes, group conversations, and text messaging.

## Repository Structure

```text
FAMILYTALK/
  mobile/       Flutter application (Android, iOS, and Chrome Web)
  backend/      Laravel REST API with Sanctum
  docs/         Project requirements, architecture, roadmap, and setup guide
  README.md
```

## Quick Start

### 1. Backend (Laravel)
```bash
cd backend
php artisan migrate
php artisan serve --host=127.0.0.1 --port=8000
```
Verify health endpoint: `GET http://127.0.0.1:8000/api/health`

### 2. Frontend (Flutter Web in Chrome)
```bash
cd mobile
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000/api
```

## Documentation

- [Requirements](docs/requirements.md)
- [Architecture](docs/architecture.md)
- [Development Roadmap](docs/development-roadmap.md)
- [Setup Guide](docs/setup-guide.md)
