# FamilyTalk — Setup & Testing Guide

## Prerequisites
- **Flutter SDK** (3.35+) with Web enabled (`flutter config --enable-web`) and **Google Chrome**
- **PHP** (8.3+) and **Composer** (2.8+)
- **MySQL** (8.0+) or **SQLite** (current default in `backend/.env`)

## 1. Backend Setup (Laravel)

```bash
cd backend
php artisan migrate
php artisan serve --host=127.0.0.1 --port=8000
```

Verify health endpoint:
```bash
curl http://127.0.0.1:8000/api/health
```

*(Optional MySQL setup: create the `familytalk` database in MySQL, set `DB_CONNECTION=mysql` and credentials in `backend/.env`, and run `php artisan migrate`.)*

## 2. Frontend Setup (Flutter Web in Chrome)

```bash
cd mobile
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000/api
```

## 3. Running Automated Tests

**Backend (`backend/`):**
```bash
php artisan test
```

**Frontend (`mobile/`):**
```bash
flutter analyze
flutter test
flutter build web
```

## 4. Testing Phase 2 End-to-End

1. Register **User A** in Chrome, choose a preferred language, and land on **Messages**.
2. Tap **Create group**, enter a family name (e.g., *Cruz Family*), and copy the generated invitation code (`XXXX-XXXX`).
3. Open **Open conversation**, send a text message, and verify it appears right-aligned as **You**.
4. Register or sign in as **User B** (in a second browser profile/incognito window), tap **Join with code**, and enter the invitation code.
5. Open the conversation as **User B**, tap **Refresh** (or reload), verify User A's message appears, send a reply, and inspect **Group details** to see both members and their preferred languages.
