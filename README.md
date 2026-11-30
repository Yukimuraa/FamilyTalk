# FamilyTalk

**Closer, in every language.**

FamilyTalk is a personal family communication application for Android and iOS designed to help family members in the Philippines and the United States stay connected across **English**, **Filipino / Tagalog**, and **Hiligaynon / Ilonggo**.

> **Current Scope: Phase 1**
> Project foundation, design system, navigation, onboarding/authentication/language screens, and Laravel Sanctum API foundation.

## Repository Structure

```text
FAMILYTALK/
  mobile/       Flutter mobile application (Android & iOS)
  backend/      Laravel REST API with Sanctum & MySQL support
  docs/         Project requirements, architecture, roadmap, and setup guide
  README.md
```

## Quick Start

### 1. Backend (Laravel)
```bash
cd backend
cp .env.example .env   # Configure MySQL credentials if not already set
php artisan key:generate
php artisan migrate
php artisan serve --host=127.0.0.1 --port=8000
```
Verify health endpoint: `GET http://127.0.0.1:8000/api/health`

### 2. Mobile (Flutter)
```bash
cd mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api
```
*(Use `http://127.0.0.1:8000/api` on iOS Simulator, or your machine's LAN IP on a physical device.)*

## Documentation

- [Requirements](docs/requirements.md)
- [Architecture](docs/architecture.md)
- [Development Roadmap](docs/development-roadmap.md)
- [Setup Guide](docs/setup-guide.md)
