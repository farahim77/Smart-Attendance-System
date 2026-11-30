# Smart Attendance Management System

Android app (Flutter) + FastAPI backend + PostgreSQL for college attendance using a rotating,
server-signed QR code plus on-device face verification. Three roles: Admin, Faculty, Student.

## Status

| Phase | What | State |
|---|---|---|
| 1 | Architecture & database design | ✅ Approved |
| 2 | Flutter foundation: theme, navigation, auth screens, role dashboards | ✅ Built, APK installs |
| 3 | FastAPI + PostgreSQL + migrations + authentication | ✅ Done |
| 4 | Admin / Faculty / Student management features | 🟡 Done, awaiting your test & approval |
| 5 | Dynamic QR sessions | ⏳ |
| 6 | Face enrollment & verification | ⏳ |
| 7 | End-to-end attendance workflow | ⏳ |
| 8 | Reports, exports, notifications | ⏳ |
| 9 | Testing & APK builds | ⏳ |

## Folders

```
mobile_app/   Flutter Android app
backend/      FastAPI server, SQLAlchemy models, Alembic migrations, tests
scripts/      start-db / stop-db / start-backend / create-databases (PowerShell)
docs/         Architecture, database, API, setup guides
```

## Documentation

- [Phase 1 architecture](docs/PHASE_1_ARCHITECTURE.md)
- [Database schema](docs/DATABASE_SCHEMA.md)
- [API documentation](docs/API_DOCUMENTATION.md)
- [Setup guide](docs/SETUP_GUIDE.md)

## Quick start (demo mode)

See [docs/SETUP_GUIDE.md](docs/SETUP_GUIDE.md) for installing Flutter, then:

```powershell
cd mobile_app
flutter create . --project-name smart_attendance --org com.smartattendance --platforms android
flutter pub get
flutter run --dart-define=USE_MOCK_API=true
```
