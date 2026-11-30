# FamilyTalk — Setup Guide

## Prerequisites
- **Flutter SDK** (3.35+ recommended) and **Dart SDK** (3.9+)
- **PHP** (8.3+) and **Composer** (2.8+)
- **MySQL** (8.0+ / Laragon / XAMPP / standalone MySQL)
- **Git**

## 1. Backend Setup (Laravel + MySQL)

1. Navigate to the backend directory:
   ```bash
   cd backend
   ```
2. Install PHP dependencies (if not already installed):
   ```bash
   composer install
   ```
3. Copy `.env.example` to `.env` if `.env` does not exist, and generate an application key:
   ```bash
   cp .env.example .env
   php artisan key:generate
   ```
4. Create the MySQL database:
   ```sql
   CREATE DATABASE familytalk CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
   ```
5. Update `backend/.env` with your MySQL connection details:
   ```dotenv
   DB_CONNECTION=mysql
   DB_HOST=127.0.0.1
   DB_PORT=3306
   DB_DATABASE=familytalk
   DB_USERNAME=root
   DB_PASSWORD=
   ```
6. Run database migrations:
   ```bash
   php artisan migrate
   ```
7. Start the local API server:
   ```bash
   php artisan serve --host=127.0.0.1 --port=8000
   ```
8. Verify the health endpoint:
   ```bash
   curl http://127.0.0.1:8000/api/health
   ```

### Running Backend Tests
```bash
cd backend
php artisan test
```
*(Backend tests use SQLite `:memory:` as configured in `phpunit.xml` so they run independently of your local MySQL data.)*

## 2. Mobile Setup (Flutter)

1. Navigate to the mobile directory:
   ```bash
   cd mobile
   ```
2. Fetch dependencies:
   ```bash
   flutter pub get
   ```
3. Run static analysis and widget tests:
   ```bash
   flutter analyze
   flutter test
   ```
4. Run the app against your local Laravel server:
   - **Android Emulator** (`10.0.2.2` maps to host `127.0.0.1`):
     ```bash
     flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api
     ```
   - **iOS Simulator**:
     ```bash
     flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000/api
     ```
   - **Physical Device** (replace with your computer's LAN IP):
     ```bash
     flutter run --dart-define=API_BASE_URL=http://192.168.1.100:8000/api
     ```
