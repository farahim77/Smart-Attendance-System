# API Documentation

Status: **Implemented (Phase 3).** Every endpoint below is live in the FastAPI server and
covered by automated tests (`backend/tests`). With the server running, interactive docs are at
`http://localhost:8000/docs` (disabled when `ENVIRONMENT=production`). Later phases add their
endpoints here.

### GET /api/health
200 `{ "status": "ok", "environment": "development" }` — also checks the database connection.

## Conventions

- Base path: `/api`
- JSON bodies, `snake_case` fields, timestamps in ISO-8601 UTC (`2026-11-30T03:30:00Z`).
- Auth: `Authorization: Bearer <access_token>` on every endpoint except login, refresh,
  forgot-password.
- Percentages are numbers 0–100 with up to 1 decimal, or `null` when nothing has been
  conducted yet (never `0` in that case).
- Errors always look like:

```json
{ "error": { "code": "invalid_credentials", "message": "Incorrect email or password." } }
```

`message` is safe to show to users. Common codes: `validation_error` (422), `unauthorized` (401),
`forbidden` (403), `password_change_required` (403 — user still has a temporary password),
`profile_missing` (404 — e.g. a student account without a student profile), `not_found` (404),
`conflict` (409), `account_locked` (423), `rate_limited` (429), `server_error` (500).

Roles: the role inside the JWT is informational only. The server re-reads the user from the
database on every request and checks role, `is_active` and `token_version`.

## User object

```json
{
  "id": "6f1c…",
  "email": "student@college.edu",
  "full_name": "Aarav Patel",
  "role": "student",
  "must_change_password": false
}
```

`role` ∈ `admin | faculty | student`.

---

## Authentication

### POST /api/auth/login
Request: `{ "email": "…", "password": "…" }`

200:
```json
{
  "access_token": "…",
  "refresh_token": "…",
  "token_type": "bearer",
  "expires_in": 900,
  "user": { …User… }
}
```
401 `invalid_credentials` · 403 `account_disabled` · 423 `account_locked` · 429 `rate_limited`

### POST /api/auth/refresh
Request: `{ "refresh_token": "…" }` → 200 same shape as login (new **rotated** refresh token).
401 if expired, revoked or reused (reuse revokes the whole token family).

### POST /api/auth/logout
Request: `{ "refresh_token": "…" }` → 204. Revokes that refresh token.

### GET /api/auth/me
200: `User`.

### POST /api/auth/change-password
Request: `{ "current_password": "…", "new_password": "…" }` → **200, same shape as login**.
Signs the user out on every device (all refresh tokens revoked, all access tokens invalid) and
returns fresh tokens for the current device, which the app saves.
400 `invalid_password` (current wrong) · 422 `validation_error` (new password too weak:
min 8 chars, at least one letter and one digit, or same as current). Limited to 5/min.

Login locks the account for 15 minutes after 5 wrong passwords in a row (423 `account_locked`).
Login is limited to 5 requests/min per IP address (429).

### POST /api/auth/forgot-password
Request: `{ "email": "…" }` → 202 `{ "message": "If that email belongs to an active account, a reset code has been sent. …" }`
(The same answer whether or not the account exists, so emails can't be probed.)
Emails an 8-character code valid for 30 minutes.
503 `email_not_configured` when SMTP isn't set up · 502 `email_failed` if sending failed.

### POST /api/auth/reset-password
Request: `{ "email": "…", "code": "AB12CD34", "new_password": "…" }` → 204.
400 `invalid_code`. A code works once. (The app screen for entering the code is added in Phase 4.)

---

## Dashboards

### GET /api/student/dashboard  (role: student)
```json
{
  "overall_percent": 80.0,
  "conducted": 125,
  "present": 100,
  "absent": 24,
  "pending_review": 1,
  "min_percent": 75,
  "subjects": [
    { "subject_id": "…", "code": "CS303", "name": "Operating Systems",
      "conducted": 24, "present": 15, "percent": 62.5 }
  ],
  "recent": [
    { "session_id": "…", "subject_name": "Operating Systems",
      "starts_at": "2026-11-29T05:45:00Z", "status": "pending_review" }
  ]
}
```
`status` ∈ `present | absent | pending_review | excused`. `recent` holds the latest 10.

### GET /api/faculty/dashboard  (role: faculty)
```json
{
  "assigned_subjects": 2,
  "assigned_sections": 3,
  "total_students": 182,
  "average_percent": 78.4,
  "min_percent": 75,
  "today_sessions": [ …SessionSummary… ],
  "recent_sessions": [ …SessionSummary… ]
}
```
SessionSummary:
```json
{ "id": "…", "subject_code": "CS301", "subject_name": "Data Structures",
  "section_label": "SE Comp A", "starts_at": "…", "ends_at": "…",
  "status": "open", "present_count": 31, "total_students": 60 }
```
`status` ∈ `scheduled | open | closed | cancelled`.

### GET /api/admin/dashboard  (role: admin)
```json
{
  "total_students": 1240,
  "total_faculty": 86,
  "total_departments": 6,
  "total_classes": 32,
  "today_sessions": 41,
  "today_present": 1012,
  "today_absent": 168,
  "average_percent": 81.2,
  "min_percent": 75,
  "monthly_trend": [ { "month": "2026-06", "percent": 84.1 } ]
}
```
`monthly_trend` covers the last 6 months, oldest first.

---

## Phase 4 — Management (all implemented and tested)

All `/api/admin/*` routes require role **admin**. Lists of departments/courses/subjects/classes
hide inactive items unless `?include_inactive=true`. "Delete" for these = `PUT … {"is_active": false}`
(history is kept). Duplicate codes/names/emails → 409 `conflict`.

### Academic structure
| Method & path | Body / query | Notes |
|---|---|---|
| GET/POST `/admin/departments` | `{code, name}` | code upper-cased |
| PUT `/admin/departments/{id}` | `{code?, name?, is_active?}` | |
| GET `/admin/courses?department_id=` · POST `/admin/courses` | `{department_id, code, name, duration_years, total_semesters}` | |
| PUT `/admin/courses/{id}` | any of the above + `is_active` | |
| GET `/admin/subjects?course_id=` · POST `/admin/subjects` | `{course_id, code, name, semester, credits?}` | code unique per course |
| GET `/admin/classes?course_id=` · POST `/admin/classes` | `{course_id, academic_year:"2026-27", semester, name}` | one per course+year+semester |
| GET `/admin/sections?class_id=` · POST `/admin/sections` | `{class_id, name, room?}` | response adds `label` ("SE Comp A") and `student_count` |
| PUT `/admin/sections/{id}` | `{name?, room?, geo_lat?, geo_lng?, geo_radius_m?}` | geofence fields must be set together |
| DELETE `/admin/sections/{id}` | | 409 if it has students, assignments or sessions |
| GET `/admin/sections/{id}/students` | | active roster |

### Assignments & enrollments
| Method & path | Body | Notes |
|---|---|---|
| GET `/admin/assignments?section_id=&faculty_id=&subject_id=` | | active only |
| POST `/admin/assignments` | `{faculty_id, subject_id, section_id}` | subject must belong to the section's course; 409 if it exists |
| DELETE `/admin/assignments/{id}` | | deactivates |
| POST `/admin/enrollments` | `{student_id, section_id}` | moves the student if already in another section of the same class (old one becomes `transferred`) |
| DELETE `/admin/enrollments/{id}` | | `withdrawn`; attendance history kept |

### Users
| Method & path | Body | Notes |
|---|---|---|
| GET `/admin/users?role=&q=&active=&section_id=&page=&page_size=` | | paged: `{items, total, page, page_size}`; items include `identifier` (roll no./employee code), `subtitle` (section/department), `profile_id` (student/faculty id) |
| GET `/admin/users/{id}` | | detail with `student` / `faculty` blocks |
| POST `/admin/students` | `{email, full_name, phone?, roll_number, enrollment_number?, department_id, course_id, admission_year, section_id?}` | **201 `{user, temporary_password}`** |
| POST `/admin/faculty` | `{email, full_name, phone?, employee_code, department_id, designation?}` | same response |
| POST `/admin/admins` | `{email, full_name, phone?}` | same response |
| PUT `/admin/users/{id}` | any profile field | role can't be changed |
| DELETE `/admin/users/{id}` | | **deactivates** and signs the user out everywhere; can't deactivate yourself |
| POST `/admin/users/{id}/activate` | | |
| POST `/admin/users/{id}/reset-password` | | `{temporary_password}`; user signed out, must change at next login |
| POST `/admin/students/import` | `{csv_text, department_id, course_id, admission_year, section_id?}` | CSV header `full_name,email,roll_number[,enrollment_number][,phone]`, max 500 rows. **All-or-nothing**: `{created:[…with temporary_password], errors:[{row, message}]}` |

Temporary passwords are random (10 chars, letters + digits), returned once, never stored in
plain text and never written to the audit log.

### Settings & audit
| Method & path | Notes |
|---|---|
| GET `/admin/settings` → `{values:{…}}` | all keys with current values |
| PUT `/admin/settings` `{values:{key: value}}` | each key validated (type + range); unknown keys rejected; every change audited |
| GET `/admin/audit-logs?action=&page=` | newest first; `action` is a prefix filter, e.g. `auth`, `user`, `settings` |

### Faculty & student
| Method & path | Role | Notes |
|---|---|---|
| GET `/faculty/classes` | faculty | own active assignments with `student_count` |
| GET `/faculty/sections/{section_id}/students?subject_id=` | faculty | only sections they teach (else 403); each student has `conducted`, `present`, `percent` in that faculty member's subject(s) |
| GET `/student/profile` | student | roll no., department, course, current section, academic year/semester |
