# Smart Attendance Management System — Phase 1: Architecture

Status: **Draft for approval** · Date: 2026-11-30
Companion document: [DATABASE_SCHEMA.md](DATABASE_SCHEMA.md)

This document is the plan. No application code is written yet. Once you approve it (or ask for
changes), Phase 2 starts.

---

## 0. What I learned from your current app screenshots

Your project folder currently contains only 9 screenshots of an existing app (Student/Teacher login,
dashboard, classes, reports, account). There is no source code in the folder, so the new project
starts fresh. The screenshots still tell us what to keep and what to fix:

| What the screenshots show | What we will do in the new app |
|---|---|
| Clean blue Material look, rounded cards, bottom navigation | **Keep** this visual direction as the base theme (plus dark mode). |
| User picks "Student Login" or "Teacher Login" themselves | **Change.** One login screen. The **server** decides the role from the account. A user choosing their own role is exactly what the spec forbids ("never trust a role supplied by the client"). |
| Public "Create account" link | **Remove.** In a college system the Admin creates accounts (single add + bulk CSV import). Open sign-up lets anyone in. |
| Students join a class by typing a teacher's code | **Change.** Admin assigns students to sections. (Codes can return later as an optional feature, but they are weaker.) |
| No Admin role | **Add** the full Admin panel. |
| Dashboard shows **0%** for a student with **0 classes** | **Fix.** 0 ÷ 0 is not 0%. Show "No classes conducted yet" instead of a red 0%. |
| "YOUR ATTENDANC" text cut off by the "Getting started" chip; date wraps to two lines | **Fix** with responsive layouts and text that wraps/scales properly. |
| A floating purple wrench button covers the "Account" tab | That looks like a developer/debug overlay from the tool that built the old app. It must never be in a real build. |
| Month typed as text "YYYY-MM" | **Replace** with a month/date-range picker. |
| "Updated every 15 s" polling everywhere | Poll only on live screens (faculty live attendance). Use push notifications elsewhere — saves battery and server load. |

---

## 1. The big picture (in plain words)

There are three pieces:

1. **The Android app (Flutter).** What students, faculty and admins hold in their hands. It shows
   screens, scans QR codes, runs the camera for the face check, and talks to the server. It is
   *never* trusted to decide anything important on its own.
2. **The server (FastAPI, Python).** The "brain and the referee". It checks passwords, decides who
   is allowed to do what, creates and validates QR codes, compares faces, and writes attendance.
3. **The database (PostgreSQL).** The permanent memory. Users, classes, sessions, attendance,
   audit logs, encrypted face templates.

```mermaid
flowchart LR
    subgraph Phone["Android phone (Flutter app)"]
        UI[Screens<br/>Admin / Faculty / Student]
        CAM[Camera<br/>QR scan + face capture]
        MLK[ML Kit<br/>face detection + landmarks]
        TFL[TensorFlow Lite<br/>face embedding model]
        SS[Secure storage<br/>tokens only]
    end

    subgraph Server["Backend server (FastAPI)"]
        API[REST API + JWT + RBAC]
        QR[QR token service<br/>HMAC signed, rotating]
        FACE[Face match service<br/>decrypt + compare]
        ATT[Attendance service<br/>transactions, no duplicates]
        REP[Reports<br/>PDF + Excel]
        NOTI[Notification service]
        AUD[Audit log writer]
    end

    DB[(PostgreSQL)]
    FCM[Firebase Cloud Messaging]

    UI -->|HTTPS + JWT| API
    CAM --> MLK --> TFL -->|embedding over HTTPS| API
    API --> QR & FACE & ATT & REP & NOTI & AUD
    QR & FACE & ATT & REP & AUD --> DB
    NOTI --> FCM -->|push| Phone
```

### Why this split matters
Anything that runs on the phone can be modified by a determined student (rooted phone, patched
APK). So the phone **collects** (scans the QR, captures the face, computes the embedding) and the
server **decides** (is the QR valid? is this student enrolled? does the face match? already
marked?).

---

## 2. Technology decisions

All packages below are real and actively maintained as of this writing. Exact versions get pinned
in Phase 2/3 after checking compatibility with the Flutter and Python versions you install.

### 2.1 Mobile app (Flutter)

| Need | Choice | Why |
|---|---|---|
| UI framework | Flutter (stable channel), Material 3 | Spec requirement; one codebase. |
| State management | `flutter_riverpod` | Testable, no `BuildContext` gymnastics, good for async API data. |
| Navigation | `go_router` | Declarative routes + **redirect guards** so a student can never open an admin route even by deep link. |
| HTTP | `dio` | Interceptors for attaching the JWT and silently refreshing it. |
| Token storage | `flutter_secure_storage` | Uses Android Keystore. Tokens never go in plain SharedPreferences. |
| QR scanning | `mobile_scanner` | Maintained, CameraX + ML Kit barcode under the hood. |
| QR display (faculty) | `qr_flutter` | Renders the token as a QR image. |
| Camera (face) | `camera` | Front camera image stream for ML Kit. |
| Face detection | `google_mlkit_face_detection` | Detects face, landmarks, head angles, eye-open and smile probabilities (used for liveness). |
| Face embedding | `tflite_flutter` + a face-embedding `.tflite` model | See §6 — **model is chosen in Phase 6 after a license check**. |
| Charts | `fl_chart` | Bar/line/pie for dashboards. |
| Calendar | `table_calendar` | Student monthly attendance calendar. |
| Push | `firebase_messaging` (+ `flutter_local_notifications`) | FCM push. |
| Dates/formatting | `intl` | Locale-aware dates. |

### 2.2 Backend (Python)

| Need | Choice | Why |
|---|---|---|
| Web framework | FastAPI | Spec requirement; auto-generated Swagger docs at `/docs`. |
| Validation | Pydantic v2 + `pydantic-settings` | Request/response schemas; settings loaded from `.env`. |
| ORM | SQLAlchemy 2.0 (**synchronous** style) | Simpler to learn and debug than async; FastAPI runs sync routes in a thread pool, which is plenty for a college. |
| DB driver | `psycopg` (v3) | Current PostgreSQL driver. |
| Migrations | Alembic | Spec requirement. |
| Password hashing | Argon2id via `argon2-cffi` | Current best practice (stronger than bcrypt against GPU cracking). |
| JWT | `PyJWT` | Small and well-maintained. |
| Rate limiting | `slowapi` | Per-IP / per-user limits on login, QR validation, face verify. |
| Encryption of face templates | `cryptography` (AES-256-GCM) | Authenticated encryption; key comes from environment, never the DB. |
| PDF export | `reportlab` | Mature, no system dependencies on Windows. |
| Excel export | `openpyxl` | Writes `.xlsx`. |
| Push | `firebase-admin` | Sends FCM messages server-side. |
| Tests | `pytest` + FastAPI `TestClient` (`httpx`) | Against a real PostgreSQL test database (not SQLite — we rely on Postgres constraints). |
| Server | `uvicorn` (dev), `gunicorn` + `uvicorn` workers behind Nginx/HTTPS (prod) |

### 2.3 Database
PostgreSQL 16 or newer. All timestamps stored as `timestamptz` in **UTC**; the institution's
timezone (e.g. `Asia/Kolkata`) is a system setting used only for display and "what is today".

---

## 3. Roles and permissions

The role lives in the `users.role` column and is copied into the JWT by the server at login.
Every API route declares which role(s) may call it, and **ownership** is checked in addition to
role (a faculty member can only touch *their own* sessions and assigned sections).

| Capability | Admin | Faculty | Student |
|---|:-:|:-:|:-:|
| Manage users, departments, courses, subjects, classes, sections | ✅ | ❌ | ❌ |
| Assign faculty → subject+section, students → section | ✅ | ❌ | ❌ |
| Configure rules (min %, QR timing, face threshold, retries, geofence) | ✅ | ❌ | ❌ |
| Approve / reject face enrollments | ✅ | ✅ (own sections, if Admin enables it) | ❌ |
| Create / open / close / cancel attendance session | ❌ | ✅ own assignments | ❌ |
| View live attendance | ✅ all | ✅ own sessions | ❌ |
| Edit an attendance record (reason mandatory, audited) | ✅ | ✅ own sessions | ❌ |
| Approve "pending review" attendance (face failed) | ✅ | ✅ own sessions | ❌ |
| Reports & exports | ✅ everything | ✅ own subjects/sections | ✅ own record only |
| Scan QR + face verify to mark attendance | ❌ | ❌ | ✅ |
| Enroll / delete own face template | ❌ | ❌ | ✅ |
| View audit logs | ✅ | ❌ | ❌ |

---

## 4. Core workflow: QR + face attendance

### 4.1 Sequence

```mermaid
sequenceDiagram
    autonumber
    actor F as Faculty app
    actor S as Student app
    participant API as Server
    participant DB as PostgreSQL

    F->>API: POST /attendance/sessions (assignment, date, times, duration)
    API->>DB: check faculty owns assignment; insert session (status=scheduled)
    F->>API: POST /attendance/sessions/{id}/open
    API->>DB: status=open, opens_at, closes_at, random per-session secret
    loop every rotation period (e.g. 10 s)
        F->>API: POST /attendance/sessions/{id}/qr
        API-->>F: signed token for current time window
        Note over F: shows big QR + timer + live count
    end

    S->>S: scan QR with back camera
    S->>API: POST /attendance/validate-qr {token}
    API->>DB: verify signature, window, session open,<br/>student enrolled in that section, not already marked
    API->>DB: create attempt (expires in ~2 min) + random liveness challenge
    API-->>S: attempt_id, subject, challenge e.g. ["blink","turn_left"]

    S->>S: front camera; ML Kit checks challenge steps;<br/>TFLite makes embedding from live frames
    S->>API: POST /face/verify {attempt_id, embedding, liveness result}
    API->>DB: load + decrypt student's approved template
    API->>API: cosine similarity ≥ threshold ?
    alt match
        API->>DB: attempt.status = face_passed
        S->>API: POST /attendance/mark {attempt_id}
        API->>DB: single transaction: INSERT record (UNIQUE session+student)
        API-->>S: name, subject, date, time, "Verified"
        API-->>F: live count +1 (next poll)
    else no match (retries left)
        API-->>S: "Face not matched, try again" (retry count shown)
    else retries exhausted
        API->>DB: record status = pending_review
        API-->>S: "Sent to your faculty for review" (NOT marked absent)
    end

    F->>API: POST /attendance/sessions/{id}/close
    API->>DB: transaction: status=closed; insert ABSENT for enrolled students with no record
```

### 4.2 How the dynamic QR token works (plain words)

When a session opens, the server creates a random **session secret** (32 bytes) and stores it.
Time is split into small windows (default 10 s). For each window the QR contains:

```
SA1.<session_id>.<window_number>.<signature>
signature = HMAC-SHA256( server_master_key , session_secret | session_id | window_number )
```

- **Unique per session**: the session id and secret differ for each session.
- **Short expiry / refreshes**: the window number changes every 10 s; the server accepts only the
  current window and the one just before (to tolerate network delay). Both values are settings.
- **Cannot be forged**: without the server key, nobody can compute a valid signature.
- **Dies when the session closes**: validation checks `status = open` and `now < closes_at`.
- **No personal data**: only a session id, a number and a signature.
- **Reuse prevented**: an old window is rejected; and the database refuses a second attendance
  row for the same student + session no matter what.

### 4.3 Proxy attendance — what this stops and what it doesn't (honest view)

| Attack | Stopped? | How |
|---|---|---|
| Friend marks attendance for an absent student on the friend's phone | ✅ | Login is per-student; the friend's face won't match the absent student's template. |
| Student photographs the QR and uses it 5 minutes later | ✅ | Window expired. |
| Student marks twice | ✅ | `UNIQUE(session_id, student_id)` in the database + check in the service. |
| Student scans another class's QR | ✅ | Server checks the student's section matches the session's section. |
| **Someone in class live-forwards the QR (WhatsApp/video call) to an absent student, who verifies their own face at home within ~10 s** | ⚠️ Partially | Short rotation makes it hard but not impossible. **Optional mitigation:** classroom geofence (GPS radius) as an Admin setting. GPS can also be spoofed on rooted phones, so this raises the bar, it is not proof. |
| Holding up a photo/video of the student's face | ⚠️ Partially | Randomised liveness challenge (blink / turn head / smile in random order). This defeats a static photo but **not** a good deepfake/3D mask, and liveness runs on the phone, so a patched app could fake it. |
| Patched APK sends a fake "liveness passed" + an embedding computed from a stolen photo | ⚠️ Partially | Rate limiting, per-attempt server nonces, audit trail, faculty can see suspicious patterns. Optional later: Google Play Integrity API to reject modified apps. |

The system will **never** claim to be spoof-proof in its UI or documentation.

### 4.4 Fair-treatment rules for face verification
- Face failure never auto-marks a student absent. After the configured number of retries
  (default 3) the record becomes **Pending review** and the faculty approves/rejects it.
- Students without an approved face enrollment (or who opt out / cannot use it) get a
  **supervised manual** path: faculty marks them present from the live screen; the record is
  saved with `method = manual` and audited.
- Admin can disable "face required" per session (e.g. camera broken in a lab).

---

## 5. Face enrollment workflow

```mermaid
stateDiagram-v2
    [*] --> NotRegistered
    NotRegistered --> PendingApproval: student consents + submits samples
    PendingApproval --> Approved: admin/faculty approves
    PendingApproval --> Rejected: rejected with reason
    Rejected --> PendingApproval: student re-submits
    Approved --> ReEnrollmentRequired: model upgraded / admin request
    ReEnrollmentRequired --> PendingApproval: student re-submits
    Approved --> NotRegistered: student requests deletion
    PendingApproval --> NotRegistered: student requests deletion
```

Steps on the phone:
1. Privacy notice (what is collected, why, how long, how to delete) — versioned text.
2. Explicit consent checkbox; consent time + notice version saved.
3. Guided capture: 5 samples (straight, slight left, slight right, slight up, slight down).
4. Quality checks with ML Kit before accepting a frame: exactly one face, face large enough,
   eyes open, head angle within limits, not blurry, adequate brightness.
5. TFLite computes an embedding for each sample on the phone; the app averages and normalises them
   into one template.
6. App sends the template (HTTPS) → server encrypts with AES-256-GCM → stored in `face_enrollments`.
7. **No raw photos stored**, with one exception you should approve: to let an approver confirm the
   enrollment is really that student, the app sends **one small face thumbnail**, stored encrypted
   and **deleted automatically the moment the enrollment is approved or rejected**. The alternative
   is in-person enrollment only (faculty stands with the student while they enroll) and no
   thumbnail at all.

Deletion: "Delete my face data" wipes the template and thumbnail immediately; only an audit line
"biometric data deleted by user at <time>" remains (no biometric content).

---

## 6. Face recognition model — how it will be chosen (Phase 6)

**Detection ≠ recognition.** ML Kit only finds a face and its landmarks. Identity comes from a
separate **embedding model** that turns a face into a vector of numbers (e.g. 128 or 512 values).
Two photos of the same person give vectors that point in nearly the same direction; we measure that
with cosine similarity and compare to a threshold.

I will **not** pick a model file now, because licensing is the trap here:
- Many popular face-recognition weights (for example InsightFace's pretrained models) are released
  for **non-commercial research use only**. A college deployment may or may not count as
  commercial — that needs a clear licence, not a guess.
- Many "MobileFaceNet.tflite" files on GitHub have no clear licence or unknown training data.

Phase 6 gate:
1. Shortlist 2–3 candidate models with an explicit permissive licence covering the weights.
2. Confirm each runs in `tflite_flutter` on a mid-range Android phone in < 150 ms per frame.
3. Measure accuracy on a small consenting test group to set the threshold (false accept vs false
   reject), and store that threshold as a setting.
4. Record the model name, version, licence and SHA-256 hash of the file in the docs.

Every stored template records `model_name` + `model_version`. Templates from different models
cannot be compared, so changing the model sets all enrollments to **Re-enrollment required**.

---

## 7. Security approach

| Area | Approach |
|---|---|
| Passwords | Argon2id hashes. Min length 8, checked against a small common-password list. Admin-created accounts get a one-time temporary password and must change it on first login. |
| Tokens | Access JWT valid 15 min (contains user id, role, token version). Refresh token valid 14 days, random 256-bit, **stored hashed**, **rotated on every use**; reuse of an old refresh token revokes the whole token family (theft detection). Logout revokes it. |
| Role checks | FastAPI dependencies `require_role(...)` + ownership checks in services. Role from the database/JWT only. |
| Deactivation | Deactivating a user bumps `token_version` → existing access tokens die within seconds. |
| Input validation | Pydantic schemas with lengths, formats, enums; SQLAlchemy parameterised queries (no SQL injection). |
| Errors | Uniform JSON `{ "error": { "code", "message" } }`; no stack traces or SQL in responses. |
| Rate limits | Login 5/min per IP+email; validate-qr 10/min per student; face verify 6/min per student. |
| CORS | Mobile apps don't need CORS; it is locked to an explicit allow-list (empty by default) for a future web admin. |
| Transport | HTTPS in production (Let's Encrypt via Nginx). Cleartext HTTP allowed **only** in the debug build for your LAN IP during development. |
| Secrets | `.env` file (never committed) — DB URL, JWT secret, QR master key, face-template encryption key, Firebase credentials path. `.env.example` lists names only. |
| Biometrics | AES-256-GCM encrypted at rest; never returned by any API; excluded from logs; only the face service module can decrypt. Key rotation supported via `key_version`. |
| Audit | Every create/update/delete of users, assignments, sessions, attendance edits, setting changes, enrollment decisions, logins/failed logins goes to `audit_logs`, which the app user cannot update or delete (DB trigger). |
| Attendance integrity | Unique constraint + transaction + `SELECT … FOR UPDATE` on the attempt row, so double-taps or parallel requests can't create two rows. |
| Device | Tokens in Android Keystore via secure storage; screenshots of the QR are fine (it expires), but the face screen sets `FLAG_SECURE` to block screen recording. |

---

## 8. Attendance rules & percentage

- **Conducted classes** for a student = sessions with status `closed` (not cancelled) for sections
  the student was enrolled in on that date.
- **Present** = records with status `present` (includes manual and approved review).
- `pending_review` counts as conducted but **not** present until decided — shown with its own colour.
- `excused` (e.g. approved medical leave) is removed from both numerator and denominator — this is
  a setting you can turn off if your college doesn't excuse.
- **Percentage = present ÷ conducted × 100**, rounded to 1 decimal; if conducted = 0, shown as
  "—" not 0%.
- **Defaulter** = below the minimum (default 75%). Low-attendance push alert when a student drops
  below the threshold (sent once per crossing, not every class).

---

## 9. Notifications

Every notification is saved in the `notifications` table (so the in-app inbox works even when push
fails) **and** sent via FCM if the user has a registered device.

| Event | Who gets it |
|---|---|
| Attendance marked | Student |
| Attendance pending review / reviewed | Student |
| Attendance corrected by faculty/admin | Student |
| Session opened for your section | Students of that section (optional, setting) |
| Session cancelled | Students of that section |
| Low attendance warning | Student |
| Face enrollment approved / rejected | Student |
| Admin announcement | Chosen audience (all / department / section / role) |

FCM needs a free Firebase project — setup is explained in Phase 8.

---

## 10. API overview

All routes are under `/api`. Swagger UI at `/docs` is generated automatically; `docs/API_DOCUMENTATION.md`
will be written in Phase 3/4. Your list is kept, with these additions/adjustments:

| Added / changed | Why |
|---|---|
| `GET /api/auth/me`, `POST /api/auth/change-password` | App needs current user + forced first-login password change. |
| `POST /api/auth/reset-password` | Second half of forgot-password (token from email). |
| `POST /api/attendance/sessions/{id}/open`, `/cancel` | Sessions are created ahead of time and opened when class starts. |
| `PATCH /api/attendance/records/{id}` | Faculty/admin edit with mandatory `reason`. |
| `POST /api/attendance/records/{id}/review` | Approve/reject pending-review records. |
| `POST /api/attendance/sessions/{id}/manual` | Supervised manual marking. |
| `GET/POST/PUT/DELETE /api/admin/departments | courses | subjects | classes | sections` | Admin CRUD the spec lists but the API list omitted. |
| `POST /api/admin/assignments/faculty`, `/assignments/students`, `POST /api/admin/students/import` | Assignments + bulk CSV import. |
| `GET/PUT /api/admin/settings`, `GET /api/admin/audit-logs` | Rules and audit. |
| `GET /api/face/enrollments` (admin/faculty), `POST /api/face/enrollments/{id}/decision` | Approval queue. |
| `GET /api/notifications`, `POST /api/notifications/{id}/read`, `POST /api/devices` | Inbox + FCM token registration. |
| `GET /api/reports/defaulters`, `/class`, `/faculty`, `/department`, `/weekly` | Reports listed in §8 of the spec. |

Forgot-password needs an email sender (SMTP, e.g. a Gmail app password or a transactional email
service). Until that's configured, "Forgot password" tells the user to contact the admin, and the
admin can reset the password — no fake "email sent" message.

---

## 11. Demo data vs real data

Demo data never lives in the real database. A seed script (`python -m app.scripts.seed_demo`)
fills a **separate database** (`smart_attendance_demo`) with sample departments, users and
sessions. The app shows a "DEMO" banner when the server reports `environment = demo`. Production
starts empty; the first admin is created with `python -m app.scripts.create_admin` which asks for
the password interactively (nothing hard-coded).

---

## 12. Project folder structure

I've kept your structure and made the Flutter side **feature-first** (each feature keeps its
screens, state and API calls together) — easier to find things than one giant `screens/` folder.

```
smart_attendance/                      (this folder: "Smart attendence")
├── README.md
├── .gitignore
├── .env.example
├── docs/
│   ├── PHASE_1_ARCHITECTURE.md        ← this file
│   ├── DATABASE_SCHEMA.md
│   ├── API_DOCUMENTATION.md           (Phase 3–4)
│   ├── SETUP_GUIDE.md                 (Phase 2–3)
│   ├── FACE_MODEL.md                  (Phase 6: model, licence, threshold)
│   └── reference-screens/             (your old app screenshots)
│
├── backend/
│   ├── requirements.txt               (pinned)
│   ├── requirements-dev.txt           (pytest, etc.)
│   ├── alembic.ini
│   ├── migrations/
│   │   ├── env.py
│   │   └── versions/
│   ├── app/
│   │   ├── main.py                    (creates FastAPI app; run: uvicorn app.main:app)
│   │   ├── core/                      config.py, security.py (hashing, JWT), crypto.py (AES-GCM),
│   │   │                              deps.py (current user, require_role), rate_limit.py,
│   │   │                              errors.py, logging.py
│   │   ├── database/                  session.py, base.py
│   │   ├── models/                    one file per table group (user.py, academic.py,
│   │   │                              attendance.py, face.py, notification.py, audit.py …)
│   │   ├── schemas/                   Pydantic request/response models
│   │   ├── repositories/              DB queries only
│   │   ├── services/                  business rules: auth, qr, attendance, face, report,
│   │   │                              notification, audit, settings
│   │   ├── api/routes/                auth.py, admin.py, faculty.py, attendance.py, face.py,
│   │   │                              reports.py, notifications.py
│   │   ├── scripts/                   create_admin.py, seed_demo.py
│   │   └── utils/                     time.py, pagination.py, csv_import.py
│   └── tests/                         conftest.py (test DB), test_auth.py, test_rbac.py,
│                                      test_qr.py, test_attendance.py, test_face.py,
│                                      test_reports.py …
│
└── mobile_app/
    ├── pubspec.yaml
    ├── android/                       (network_security_config for dev, camera permissions)
    ├── assets/                        images/, models/ (face .tflite — Phase 6)
    ├── test/
    └── lib/
        ├── main.dart
        ├── app.dart                   (MaterialApp.router, theme)
        ├── core/
        │   ├── config/                (API base URL per build flavour)
        │   ├── network/               (dio client, auth interceptor, error mapping)
        │   ├── storage/               (secure token storage)
        │   ├── theme/                 (light + dark Material 3 themes, spacing, typography)
        │   ├── routing/               (go_router + role guards)
        │   └── widgets/               (stat card, empty state, error view, loading, charts)
        ├── models/                    (shared data classes)
        └── features/
            ├── auth/                  splash, onboarding, login, forgot/change password
            ├── admin/                 dashboard, users, departments/courses/subjects,
            │                          classes/sections, assignments, settings, audit, face approvals
            ├── faculty/               dashboard, my classes, session create, QR screen,
            │                          live attendance, history, edit/review, low attendance
            ├── student/               dashboard, my attendance, calendar, history, profile
            ├── attendance/            QR scanner, attempt flow, success screen (student side)
            ├── face/                  consent, enrollment capture, liveness, embedding (TFLite)
            ├── reports/               filters, charts, export download/share
            └── notifications/         inbox, FCM setup
```

Navigation (bottom bar per role, as you specified):
- **Admin:** Dashboard · Users · Classes · Subjects · Attendance · Reports · Settings
  (7 items is too many for a bottom bar → 4 tabs + a navigation drawer for the rest)
- **Faculty:** Dashboard · My Classes · Attendance · Reports · Profile
- **Student:** Dashboard · Scan QR (centre button) · My Attendance · History · Profile

---

## 13. Phase plan

| Phase | Output | You'll be able to test |
|---|---|---|
| 1 | This architecture + DB design | Read & approve |
| 2 | Flutter app foundation, theme, routing, login UI, role dashboards (wired to a mock API layer that is **clearly marked** and replaced in Phase 3) | Run app on phone/emulator, navigate |
| 3 | FastAPI, PostgreSQL, all models, Alembic migration, auth (login/refresh/logout/me), create_admin | Swagger `/docs`, real login from the phone |
| 4 | Admin CRUD + assignments + CSV import; faculty classes/subjects; student profile & records | Full admin setup of a college from the app |
| 5 | Sessions + rotating signed QR + validate-qr | Faculty shows QR, student scans, server accepts/rejects |
| 6 | Face model selection, consent, enrollment, liveness, verify, approval queue | Enroll and verify your own face |
| 7 | End-to-end QR → face → mark, pending review, manual marking, auto-absent on close | Real classroom dry run |
| 8 | Dashboards, reports, PDF/Excel, notifications/FCM | Exports and pushes |
| 9 | Full tests, bug fixes, debug & release APK | Install APK |

---

## 14. What you need to install before Phase 2/3

I checked this PC. Found: **Python 3.13.6**, **Git 2.50**. Not found: Flutter, Android SDK/Java,
PostgreSQL.

| Tool | Needed for | Notes |
|---|---|---|
| Flutter SDK (stable) | Phase 2 | https://docs.flutter.dev/get-started/install/windows — add `flutter\bin` to PATH, then run `flutter doctor`. |
| Android Studio | Phase 2 | Installs Android SDK, platform tools (`adb`) and a bundled JDK. Accept SDK licences: `flutter doctor --android-licenses`. |
| PostgreSQL 16+ (Windows installer) | Phase 3 | https://www.postgresql.org/download/windows/ — remember the password you set for the `postgres` user. |
| A physical Android phone with USB debugging | Phase 5–6 | Emulator cameras are poor for QR/face testing. |
| Firebase project (free) | Phase 8 | For push notifications. |
| SMTP credentials (optional) | Phase 8 | For forgot-password emails. |

**Python version note:** a few binary packages occasionally lag behind the newest Python. If any
package fails to install on 3.13 in Phase 3, I'll pin a compatible version or recommend
Python 3.12 — and tell you which and why.

**Phone ↔ PC during development:** the phone can't reach `localhost` on your PC. We'll either run
`adb reverse tcp:8000 tcp:8000` (USB) or use your PC's Wi-Fi IP (e.g. `http://192.168.1.5:8000`)
with the firewall rule explained in Phase 3.

---

## 15. Decisions (approved 2026-11-30 — defaults accepted)

1. **Face thumbnail for approval** (§5): ✅ store one encrypted thumbnail, deleted automatically on
   the approval/rejection decision.
2. **Geofence** (§4.3): ✅ build the optional classroom-GPS check, **off by default**.
3. **Electives**: ✅ every student in a section takes every subject assigned to that section
   (no `student_subject_enrollments` table for now).
4. **Excused status** (§8): ✅ supported; excused classes are removed from both numerator and
   denominator (`count_excused` setting).
