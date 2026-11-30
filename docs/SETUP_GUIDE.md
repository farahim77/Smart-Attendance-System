# Setup Guide

This guide grows with each phase. It covers the **mobile app** (sections 1–4) and the
**backend + database** (section 5).

All commands are for **PowerShell on Windows**.

### What is installed on this PC (as of 2026-11-30)

| Tool | Location |
|---|---|
| Flutter 3.50.1 (Dart 3.14) | `C:\dev\flutter` (on your user Path) |
| Temurin JDK 21 | `C:\dev\jdk-21` (`JAVA_HOME`) |
| Android SDK (platform 36, build-tools 36.1, NDK 28.2) | `D:\Android\Sdk` |
| PostgreSQL 17.12 (portable, no Windows service) | program `C:\dev\pgsql`, data `C:\dev\pgsql-data` |
| Python 3.13 virtual environment for the backend | `backend\.venv` |

> Google has deprecated `sdkmanager`. If you install SDK packages yourself, use slash names,
> e.g. `sdkmanager "platforms/android-36"` — the old `platforms;android-36` form fails.

---

## 1. Install the tools (one time)

### 1.1 Flutter SDK
1. Download the Flutter SDK for Windows (stable channel):
   https://docs.flutter.dev/get-started/install/windows/mobile
2. Extract it to a path **without spaces**, e.g. `C:\dev\flutter`
   (not inside `Program Files` or OneDrive).
3. Add `C:\dev\flutter\bin` to your user `Path`
   (Start → "Edit environment variables for your account" → Path → New).
4. Open a **new** PowerShell window and check:

```powershell
flutter --version
```

### 1.2 Android Studio
1. Install Android Studio: https://developer.android.com/studio
2. On first launch let it install the **Android SDK**, **SDK Platform-Tools** and
   **Android SDK Command-line Tools** (Settings → Languages & Frameworks → Android SDK → SDK Tools).
3. Install the **Flutter** plugin (Settings → Plugins), which also installs Dart.
4. Accept the Android licences:

```powershell
flutter doctor --android-licenses
```

5. Check everything (fix anything with a red ✗ before continuing — "Visual Studio" and
   "Chrome" warnings can be ignored, we only build for Android):

```powershell
flutter doctor
```

### 1.3 A device to run on
- **Real phone (recommended):** Settings → About phone → tap *Build number* 7 times →
  Developer options → enable **USB debugging** → connect by USB → accept the prompt on the phone.
- **Emulator:** Android Studio → Device Manager → Create device (e.g. Pixel 7, API 34+).

Check that Flutter sees it:

```powershell
flutter devices
```

---

## 2. Create the Android project files (one time)

The repository contains the Dart code (`lib/`, `test/`, `pubspec.yaml`) but not the
generated Android build files. Generate them — this **does not overwrite** existing files:

```powershell
cd "C:\Users\Farahim\OneDrive\Desktop\Smart attendence\mobile_app"
```

```powershell
flutter create . --project-name smart_attendance --org com.smartattendance --platforms android
```

Then download the packages:

```powershell
flutter pub get
```

> If `flutter pub get` reports a version conflict, run `flutter pub upgrade --major-versions`
> and send me the full error output so I can pin compatible versions.

> **OneDrive tip:** OneDrive syncing the `build` folder can slow builds or lock files. If you see
> "file in use" errors, pause OneDrive sync while building, or move the project to `C:\dev\`.

---

## 3. Run the app

### 3.1 Demo mode (works now, no server needed)
Sample data only; a red **DEMO** ribbon is shown and nothing is saved.

```powershell
flutter run --dart-define=USE_MOCK_API=true
```

Demo accounts (also offered as tap-to-fill chips on the login screen), password `Demo@1234`:

| Email | Role |
|---|---|
| admin@demo.edu | Admin |
| faculty@demo.edu | Faculty |
| student@demo.edu | Student |

### 3.2 Real mode (talks to the FastAPI server — see section 5)
Real phone on the same Wi-Fi as your PC (replace with your PC's IP from `ipconfig`).
Use a **debug** build: only debug builds may use plain `http://` to reach your PC.

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.5:8000
```

Or build an APK to install by file/QR:

```powershell
flutter build apk --debug --dart-define=API_BASE_URL=http://192.168.1.5:8000
```

If the server isn't running, the app shows "Can't reach the server" with a working
**Try again** button.

---

## 4. Run the automated tests

```powershell
flutter test
```

```powershell
flutter analyze
```

`test/api_contract_test.dart` reads JSON captured from the real server (`test/fixtures/`), so it
fails if the app can no longer understand the server's responses.

---

## 5. Backend and database

Everything secret lives in `backend\.env` (created for you with random values; never commit it).
`backend\.env.example` lists every setting with an explanation.

### 5.1 Start the database (after every reboot)
PostgreSQL here is portable: it does **not** start automatically.

```powershell
& "C:\Users\Farahim\OneDrive\Desktop\Smart attendence\scripts\start-db.ps1"
```

It listens on `localhost` only, so other computers can't reach the database directly.
Stop it with `scripts\stop-db.ps1`.

### 5.2 Create your administrator account (once)
You choose the password; it is typed hidden and never stored in a file.

```powershell
cd "C:\Users\Farahim\OneDrive\Desktop\Smart attendence\backend"
```

```powershell
.\.venv\Scripts\python.exe -m app.scripts.create_admin --email you@college.edu --name "Your Name"
```

### 5.3 Start the server

Real database, reachable from phones on your Wi-Fi:

```powershell
& "C:\Users\Farahim\OneDrive\Desktop\Smart attendence\scripts\start-backend.ps1" -Lan
```

Demo database (sample college with 18 students, 2 faculty, ~5 months of attendance):

```powershell
& "C:\Users\Farahim\OneDrive\Desktop\Smart attendence\scripts\start-backend.ps1" -Demo -Lan
```

The script applies any pending database migrations, then prints the address phones should use.
Open `http://localhost:8000/docs` on the PC to try every endpoint in the browser.

**Windows Firewall:** the first time, Windows may ask whether Python may accept connections.
Allow it on the network you're using, or phones can't connect. If your Wi-Fi is marked
**Public**, consider switching it to **Private** (Settings → Network & internet → Wi-Fi).

### 5.4 Demo data
The demo lives in a **separate database** (`smart_attendance_demo`) and is never mixed with real
data. Re-create it (prints a new shared password for all demo accounts):

```powershell
.\.venv\Scripts\python.exe -m app.scripts.seed_demo --reset
```

### 5.5 Backend tests
Run against the separate `smart_attendance_test` database, which is wiped on each run.

```powershell
.\.venv\Scripts\python.exe -m pytest
```

### 5.6 Database migrations
After changing models in `app\models`, generate and review a migration, then apply it:

```powershell
.\.venv\Scripts\alembic.exe revision --autogenerate -m "describe the change"
```

```powershell
.\.venv\Scripts\alembic.exe upgrade head
```
