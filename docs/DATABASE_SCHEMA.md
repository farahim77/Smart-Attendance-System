# Smart Attendance — Database Schema (PostgreSQL)

Status: **Draft for approval** (Phase 1) · Implemented as SQLAlchemy models + Alembic migration in Phase 3.

## Conventions

- Primary keys: `UUID` (generated server-side). Using UUIDs instead of 1, 2, 3… means nobody can
  guess other users' IDs from a URL. Exception: `audit_logs` uses `BIGINT` identity (huge volume,
  internal only).
- Every table has `created_at timestamptz NOT NULL DEFAULT now()`; tables whose rows change also
  have `updated_at`.
- All times are stored in UTC (`timestamptz`). Dates of a class (`session_date`) are stored as
  `date` in the institution's timezone.
- Enums are PostgreSQL enum types (listed at the end).
- "Deleting" a user, department, subject etc. is a **soft delete** (`is_active = false`) so that
  historical attendance stays intact. Hard delete is only allowed when nothing references the row.
- `ON DELETE RESTRICT` by default on foreign keys — the database refuses to orphan attendance.

## The 15 required tables + 5 supporting tables

| # | Table | Purpose |
|---|---|---|
| 1 | `users` | Login identity for everyone; holds role. |
| 2 | `students` | Student-specific profile (roll no., course). |
| 3 | `faculty` | Faculty-specific profile (employee code). |
| 4 | `departments` | e.g. Computer Engineering. |
| 5 | `courses` | e.g. B.Tech Computer Engineering (belongs to a department). |
| 6 | `subjects` | e.g. Data Structures (belongs to a course + semester). |
| 7 | `classes` | A batch of a course in an academic year/semester, e.g. "SE Comp 2026-27 Sem 3". |
| 8 | `sections` | Division inside a class, e.g. "A", "B". |
| 9 | `student_enrollments` | Student ↔ section. |
| 10 | `faculty_subject_assignments` | Faculty teaches subject to section. |
| 11 | `attendance_sessions` | One lecture/attendance window. |
| 12 | `attendance_records` | One row per student per session. |
| 13 | `face_enrollments` | Encrypted face template + approval status. |
| 14 | `notifications` | In-app inbox (+ push status). |
| 15 | `audit_logs` | Append-only history of sensitive actions. |
| 16 | `attendance_attempts` | *Supporting.* Short-lived "QR scanned, now verify face" ticket. Needed so the 3-step scan→face→mark flow can't be skipped or replayed. |
| 17 | `refresh_tokens` | *Supporting.* Hashed refresh tokens for rotation and logout. |
| 18 | `password_reset_tokens` | *Supporting.* Forgot-password one-time tokens (hashed). |
| 19 | `device_tokens` | *Supporting.* FCM push tokens per device. |
| 20 | `system_settings` | *Supporting.* Admin-configurable rules (min %, QR timing, thresholds). |

(If you choose elective support in the architecture doc §15, a 21st table
`student_subject_enrollments` is added.)

## ER diagram

```mermaid
erDiagram
    users ||--o| students : "is a"
    users ||--o| faculty : "is a"
    departments ||--o{ courses : has
    departments ||--o{ students : "home dept"
    departments ||--o{ faculty : "home dept"
    courses ||--o{ subjects : offers
    courses ||--o{ classes : "batch of"
    courses ||--o{ students : "studies"
    classes ||--o{ sections : "divided into"
    students ||--o{ student_enrollments : ""
    sections ||--o{ student_enrollments : ""
    faculty ||--o{ faculty_subject_assignments : teaches
    subjects ||--o{ faculty_subject_assignments : ""
    sections ||--o{ faculty_subject_assignments : ""
    faculty_subject_assignments ||--o{ attendance_sessions : "held as"
    attendance_sessions ||--o{ attendance_records : ""
    students ||--o{ attendance_records : ""
    attendance_sessions ||--o{ attendance_attempts : ""
    students ||--o{ attendance_attempts : ""
    attendance_attempts |o--o| attendance_records : "produces"
    students ||--o| face_enrollments : "has"
    users ||--o{ notifications : receives
    users ||--o{ audit_logs : "actor of"
    users ||--o{ refresh_tokens : ""
    users ||--o{ password_reset_tokens : ""
    users ||--o{ device_tokens : ""

    users {
        uuid id PK
        text email UK
        text password_hash
        user_role role
        bool is_active
    }
    students {
        uuid id PK
        uuid user_id FK,UK
        text roll_number UK
        uuid department_id FK
        uuid course_id FK
    }
    faculty {
        uuid id PK
        uuid user_id FK,UK
        text employee_code UK
        uuid department_id FK
    }
    sections {
        uuid id PK
        uuid class_id FK
        text name
    }
    faculty_subject_assignments {
        uuid id PK
        uuid faculty_id FK
        uuid subject_id FK
        uuid section_id FK
    }
    attendance_sessions {
        uuid id PK
        uuid assignment_id FK
        date session_date
        session_status status
        timestamptz closes_at
    }
    attendance_records {
        uuid id PK
        uuid session_id FK
        uuid student_id FK
        attendance_status status
    }
    face_enrollments {
        uuid id PK
        uuid student_id FK,UK
        bytea template_ciphertext
        face_status status
    }
```

## Table definitions

### 1. `users`
| Column | Type | Rules |
|---|---|---|
| id | uuid | PK |
| email | varchar(254) | NOT NULL; unique index on `lower(email)` |
| password_hash | text | NOT NULL (Argon2id string) |
| full_name | varchar(120) | NOT NULL |
| phone | varchar(20) | NULL |
| role | `user_role` | NOT NULL |
| is_active | boolean | NOT NULL DEFAULT true |
| must_change_password | boolean | NOT NULL DEFAULT true |
| token_version | integer | NOT NULL DEFAULT 0 — bumped to kill all sessions |
| failed_login_count | integer | NOT NULL DEFAULT 0 |
| locked_until | timestamptz | NULL — temporary lock after repeated failures |
| last_login_at | timestamptz | NULL |
| created_at / updated_at | timestamptz | |

### 2. `students`
| Column | Type | Rules |
|---|---|---|
| id | uuid | PK |
| user_id | uuid | FK → users, UNIQUE, NOT NULL |
| roll_number | varchar(30) | UNIQUE, NOT NULL |
| enrollment_number | varchar(40) | UNIQUE, NULL (university PRN etc.) |
| department_id | uuid | FK → departments |
| course_id | uuid | FK → courses |
| admission_year | smallint | CHECK 2000–2100 |
| created_at / updated_at | | |

Service rule: `users.role` must be `student` for the linked user (checked in service + DB trigger).

### 3. `faculty`
| Column | Type | Rules |
|---|---|---|
| id | uuid | PK |
| user_id | uuid | FK → users, UNIQUE, NOT NULL |
| employee_code | varchar(30) | UNIQUE, NOT NULL |
| department_id | uuid | FK → departments |
| designation | varchar(60) | NULL (Assistant Professor…) |
| created_at / updated_at | | |

### 4. `departments`
id PK · `code` varchar(10) UNIQUE · `name` varchar(120) UNIQUE · `is_active` · timestamps.

### 5. `courses`
id PK · `department_id` FK · `code` varchar(20) UNIQUE · `name` varchar(120) ·
`duration_years` smallint CHECK 1–6 · `total_semesters` smallint CHECK 1–12 · `is_active` · timestamps.

### 6. `subjects`
id PK · `course_id` FK · `code` varchar(20) · `name` varchar(120) · `semester` smallint ·
`credits` smallint NULL · `is_active` · timestamps.
UNIQUE (`course_id`, `code`).

### 7. `classes`
id PK · `course_id` FK · `academic_year` varchar(9) e.g. `2026-27` (CHECK format) ·
`semester` smallint · `name` varchar(80) · `is_active` · timestamps.
UNIQUE (`course_id`, `academic_year`, `semester`).

### 8. `sections`
id PK · `class_id` FK · `name` varchar(10) · `room` varchar(30) NULL ·
`geo_lat` / `geo_lng` numeric(9,6) NULL · `geo_radius_m` integer NULL (optional geofence) · timestamps.
UNIQUE (`class_id`, `name`).

### 9. `student_enrollments`
id PK · `student_id` FK · `section_id` FK · `status` `enrollment_status` DEFAULT `active` ·
`enrolled_on` date · `left_on` date NULL · timestamps.
UNIQUE (`student_id`, `section_id`).
Rule: one *active* section per student per class (enforced in service; checked by a partial unique
index via `class_id` copied onto the row).

### 10. `faculty_subject_assignments`
id PK · `faculty_id` FK · `subject_id` FK · `section_id` FK · `is_active` · timestamps.
UNIQUE (`faculty_id`, `subject_id`, `section_id`).
Rule: subject's course must equal the section's class's course (service check).

### 11. `attendance_sessions`
| Column | Type | Rules |
|---|---|---|
| id | uuid | PK |
| assignment_id | uuid | FK → faculty_subject_assignments, NOT NULL |
| subject_id, section_id, faculty_id | uuid | FKs, copied from the assignment at creation (fast reporting; never edited) |
| session_date | date | NOT NULL |
| scheduled_start / scheduled_end | timestamptz | CHECK end > start |
| status | `session_status` | `scheduled` → `open` → `closed`, or `cancelled` |
| opened_at / closes_at / closed_at | timestamptz | closes_at = opened_at + attendance duration |
| qr_secret | bytea | 32 random bytes; never sent to any client |
| qr_rotation_seconds | smallint | CHECK 5–120, default from settings |
| qr_grace_windows | smallint | default 1 |
| require_face | boolean | default true |
| geofence_required | boolean | default false |
| cancel_reason | text | required when cancelled |
| created_by | uuid | FK → users |
| created_at / updated_at | | |

Index: (`section_id`, `session_date`), (`faculty_id`, `session_date`), (`status`).
Partial index on `status = 'open'` for fast "currently open" lookups.

### 12. `attendance_records`
| Column | Type | Rules |
|---|---|---|
| id | uuid | PK |
| session_id | uuid | FK → attendance_sessions |
| student_id | uuid | FK → students |
| status | `attendance_status` | present / absent / pending_review / excused |
| method | `attendance_method` | qr_face / qr_only / manual / auto_absent |
| face_verified | boolean | NOT NULL DEFAULT false |
| attempt_id | uuid | FK → attendance_attempts, NULL |
| marked_at | timestamptz | NOT NULL |
| marked_by | uuid | FK → users (the student themself, or faculty/admin for manual) |
| last_modified_by | uuid | FK → users, NULL |
| modification_reason | text | NULL; **required** by service whenever status is edited |
| created_at / updated_at | | |

**UNIQUE (`session_id`, `student_id`)** — the database itself makes duplicate attendance impossible.
Index: (`student_id`, `status`).

### 13. `face_enrollments`
| Column | Type | Rules |
|---|---|---|
| id | uuid | PK |
| student_id | uuid | FK → students, UNIQUE |
| status | `face_status` | pending_approval / approved / rejected / reenrollment_required |
| template_ciphertext | bytea | AES-256-GCM encrypted embedding |
| template_nonce | bytea | 12 bytes |
| key_version | smallint | which encryption key was used |
| model_name / model_version | varchar | templates only comparable within the same model |
| embedding_dim | smallint | e.g. 128 / 192 / 512 |
| sample_count | smallint | CHECK ≥ 3 |
| review_thumbnail_ciphertext / _nonce | bytea NULL | **deleted on decision** (if you approve this option) |
| consent_given_at | timestamptz | NOT NULL |
| consent_notice_version | varchar(20) | NOT NULL |
| reviewed_by | uuid | FK → users, NULL |
| reviewed_at | timestamptz | NULL |
| rejection_reason | text | NULL |
| created_at / updated_at | | |

"Not Registered" = no row. Deletion = row deleted + audit line (no biometric content).
The ORM model for this table is **never** serialised by a normal API schema; only the face service
reads the ciphertext columns.

### 14. `notifications`
id PK · `user_id` FK · `type` `notification_type` · `title` varchar(120) · `body` text ·
`data` jsonb (e.g. session id) · `is_read` bool · `read_at` · `push_sent_at` NULL · `created_at`.
Index: (`user_id`, `is_read`, `created_at DESC`).

### 15. `audit_logs`
`id` bigint identity PK · `actor_user_id` FK NULL (NULL = system job) · `action` varchar(60)
(e.g. `attendance.edit`, `user.deactivate`, `auth.login_failed`) · `entity_type` varchar(40) ·
`entity_id` text · `old_values` jsonb · `new_values` jsonb · `reason` text NULL ·
`ip_address` inet NULL · `user_agent` text NULL · `created_at`.
**No `updated_at`** — a trigger raises an error on UPDATE or DELETE, so history can't be rewritten.
Biometric fields are never written into old/new values.

### 16. `attendance_attempts`
id PK · `session_id` FK · `student_id` FK · `qr_window` bigint · `challenge` jsonb
(e.g. `["blink","turn_left"]`) · `status` `attempt_status` · `face_failures` smallint DEFAULT 0 ·
`best_similarity` real NULL · `device_id` varchar(64) NULL · `geo_lat`/`geo_lng` NULL ·
`expires_at` timestamptz · timestamps.
Partial UNIQUE (`session_id`, `student_id`) WHERE status in an "active" state → one live attempt
per student per session.

### 17. `refresh_tokens`
id PK · `user_id` FK · `token_hash` char(64) UNIQUE (SHA-256) · `family_id` uuid ·
`expires_at` · `revoked_at` NULL · `replaced_by_id` uuid NULL · `user_agent` text · `created_at`.

### 18. `password_reset_tokens`
id PK · `user_id` FK · `token_hash` char(64) UNIQUE · `expires_at` (30 min) · `used_at` NULL · `created_at`.

### 19. `device_tokens`
id PK · `user_id` FK · `fcm_token` text UNIQUE · `platform` varchar(10) · `last_seen_at` · `created_at`.

### 20. `system_settings`
`key` varchar(60) PK · `value` jsonb · `updated_by` FK NULL · `updated_at`.

Initial keys (all editable by Admin, every change audited):

| key | default |
|---|---|
| `min_attendance_percent` | 75 |
| `qr_rotation_seconds` | 10 |
| `qr_grace_windows` | 1 |
| `default_session_minutes` | 10 |
| `attempt_ttl_seconds` | 120 |
| `face_required_default` | true |
| `face_similarity_threshold` | set in Phase 6 after testing |
| `face_max_retries` | 3 |
| `faculty_can_approve_face` | false |
| `geofence_enabled` | false |
| `count_excused` | true |
| `institution_timezone` | `Asia/Kolkata` |

## Enum types

| Enum | Values |
|---|---|
| `user_role` | admin, faculty, student |
| `enrollment_status` | active, withdrawn, transferred |
| `session_status` | scheduled, open, closed, cancelled |
| `attendance_status` | present, absent, pending_review, excused |
| `attendance_method` | qr_face, qr_only, manual, auto_absent |
| `attempt_status` | qr_validated, face_passed, face_failed, completed, review_requested, expired |
| `face_status` | pending_approval, approved, rejected, reenrollment_required |
| `notification_type` | attendance_marked, attendance_review, attendance_corrected, low_attendance, session_opened, session_cancelled, face_enrollment, announcement |

## Database triggers (migration `0001`)

| Trigger | Rule |
|---|---|
| `audit_logs_append_only` | UPDATE or DELETE on `audit_logs` raises an error. |
| `students_role_check` / `faculty_role_check` | A `students` row needs a user with role `student`; `faculty` needs `faculty`. |
| `users_role_change_check` | A user's role can't change while a student/faculty profile points at it. |

Also enforced by constraints: emails stored lowercase, `UNIQUE(session_id, student_id)` on
attendance, one active section per student per class, one active attempt per student per session.
Default `system_settings` rows are inserted by the migration.

## How duplicates and race conditions are prevented

1. `UNIQUE (session_id, student_id)` on `attendance_records` — final safety net.
2. `/attendance/mark` runs in one transaction: lock the attempt row (`SELECT … FOR UPDATE`), check
   it is `face_passed` and not expired, check the session is still open, `INSERT` the record, set
   the attempt to `completed`. If two requests race, the second waits for the lock, then sees
   `completed` and returns "already marked" (HTTP 409).
3. Closing a session runs `INSERT … SELECT` for absentees `ON CONFLICT DO NOTHING` inside the same
   transaction that sets `status = closed`.
