# ARTHA

## Quick start — one window, one address (beginner mode)

The backend serves the frontend too, so the whole app lives on **one URL**:
`http://localhost:8000` — no second terminal, no Live Server, no CORS.

```bash
# Windows: double-click  START-ARTHA.bat
# macOS / Linux:
sh start-artha.sh
```

Then open **http://localhost:8000** in the browser. That's it. First run creates
`backend/artha_local.db` (SQLite) automatically; the `.env` shipped here is
pre-configured for that local mode. OTP/verification codes print to the server
console (no SMTP configured). API docs stay at `http://localhost:8000/docs`.
The classic two-process setup (uvicorn + Live Server on :5500) still works —
`frontend/js/api.js` auto-detects which mode it's running in.

**New accounts start empty.** The dashboard shows a "Your ledger is empty"
banner with a **Load demo data** button — one click fills the account with six
months of realistic sample activity (≈180 expenses, 12 incomes, budgets,
goals) so every chart, alert and score has something to show. It can be run
again anytime (it replaces the account's expenses/incomes/budgets/goals only);
the underlying API is `POST /api/v1/demo/seed`. Chart.js is bundled locally
(`frontend/vendor/`), so the UI renders fine even without internet.

ARTHA is a Python-based AI-powered personal finance management web application built
using FastAPI and PostgreSQL. It began as **Khata**, a static HTML/CSS/JS prototype
(dark-purple passbook-themed UI); ARTHA is the real backend behind that frontend.

## Why Python / Why FastAPI

The brief for this project requires all business logic — auth, calculations, AI,
OCR, reports, security — to live in Python, with JavaScript restricted to
"display data, collect input, call APIs, update the UI." FastAPI was chosen over
Flask/Django because:

- **Pydantic v2 validation at the API boundary** — every request/response shape is
  a typed schema, not a hand-checked dict, which matters a lot once Goals/Budget
  math and AI payloads enter the picture.
- **Async-native** — the same event loop handles a DB call, an OCR job, and a
  Gemini API call without threads; SQLAlchemy 2.x's async engine matches this.
- **Free Swagger docs at `/docs`** — useful for a project you'll be asked to demo.

## Architecture

See [`docs/01-architecture.md`](docs/01-architecture.md) for the full layered
diagram (frontend → REST → routers → services → SQLAlchemy → PostgreSQL, plus the
separate AI/OCR data paths). The one rule that matters most: **routers never
contain business logic**, only services do — which is what makes services
unit-testable with Pytest independent of FastAPI/HTTP.

## Database

See [`docs/02-database-er.md`](docs/02-database-er.md) for the full ER design.
Phase 1 ships five tables: `users`, `otps`, `password_resets`, `refresh_tokens`,
`audit_logs`. Later phases add `expenses`, `income`, `budgets`, `goals`, etc. —
sketched now so foreign keys are stable, built when their phase is reached.

## API

See [`docs/03-api-design.md`](docs/03-api-design.md). Base path `/api/v1`, every
response uses the envelope:

```json
{ "success": true,  "message": "...", "data": {} }
{ "success": false, "message": "...", "error_code": "INVALID_CREDENTIALS" }
```

Interactive docs: `http://localhost:8000/docs` once the server is running.

## Authentication

JWT access tokens (15 min) + rotating refresh tokens (7 days, `HttpOnly` cookie).
Argon2id password hashing. Account lockout after 5 failed logins (15 min).
6-digit OTP, 5 min expiry, 5 max attempts. All of this is enforced in
`app/services/auth_service.py` — never in JavaScript. Full detail in
[`docs/05-security-plan.md`](docs/05-security-plan.md).

## AI

Not built yet (Phase 5). `app/ai/` is reserved for the Gemini client — the one
file in the codebase allowed to import the Gemini SDK. Services will build
prompts from real numbers already computed in Python; the model explains, it
doesn't calculate (see "Financial Health Score" in the architecture doc for why).

## OCR

Not built yet (Phase 6). `POST /api/v1/receipts/scan` will return a **draft** —
nothing is written to `expenses` until the user confirms.

## Security

Full plan in [`docs/05-security-plan.md`](docs/05-security-plan.md). Highlights:
user identity always comes from the JWT (`get_current_user`), never from a
client-supplied `user_id`; ORM-only queries (no raw SQL); secrets only via `.env`;
OTP/refresh tokens hashed at rest.

## Installation

```bash
cd backend
python3 -m venv venv && source venv/bin/activate
pip install -r requirements.txt
cp .env.example .env   # then fill in JWT_SECRET, DATABASE_URL, etc.
```

## Environment setup

See `backend/.env.example` for every variable. Generate a real `JWT_SECRET` with:

```bash
python -c "import secrets; print(secrets.token_urlsafe(64))"
```

## Running the server

Locally (needs a running Postgres — or use Docker, below):

```bash
cd backend
uvicorn app.main:app --reload
```

Or the whole stack (Postgres + API) with Docker:

```bash
docker compose up --build
```

## Running migrations

```bash
cd backend
alembic upgrade head          # apply
alembic revision --autogenerate -m "describe change"   # after changing models
```

(`app.main`'s dev lifespan hook also auto-creates tables on a fresh DB for local
convenience — Alembic is still the source of truth for schema changes.)

## Running tests

```bash
cd backend
pytest -v
```

Tests run against an in-memory SQLite DB (no Postgres needed for CI) — this is
why `app/database.py` has a portable `GUID` type instead of using PostgreSQL's
native UUID type directly. 13/13 passing for Phase 1, including the two tests
that matter most for a finance app: account lockout after 5 failed attempts, and
"User A can never see User B's data" (`test_me_returns_own_data_only`).

## Frontend connection

See [`docs/04-frontend-api-mapping.md`](docs/04-frontend-api-mapping.md).
`frontend/js/api.js` is the only file that calls `fetch()`; pages call
`api.loginUser(...)`, `api.registerUser(...)`, etc. Set
`window.ARTHA_API_BASE_URL` before `api.js` loads if the backend isn't at
`http://localhost:8000/api/v1` (e.g. when deployed).

## Deployment

`docker-compose.yml` runs Postgres + the API with health checks on both services.

Production checklist (not automatic — set these explicitly):
- `.env`: `ENVIRONMENT=production` (flips the refresh-token cookie to `Secure` and enables
  the `Strict-Transport-Security` header), a real random `JWT_SECRET`, `CORS_ORIGINS` set
  to the actual deployed frontend origin(s) — not the `localhost:5500` dev default.
- **Single worker only, deliberately** (`Dockerfile`'s `--workers 1` is not a leftover
  default — it's load-bearing). Diary/Vault unlock sessions live in process memory
  (`app/services/unlock_session_store.py`); running multiple workers or replicas would
  silently split that state across processes that can't see each other's unlocks. Scaling
  beyond one process requires moving that store to Redis first — see
  `docs/02e-database-er-phase6.md`.
- Vault files live on a Docker volume (`artha_vault_storage`) — back this up like you would
  the database; losing it loses encrypted files that can't be recovered without it.
- Tesseract (`tesseract-ocr`) is installed in the image for Phase 6 receipt scanning — if
  you ever move off this Dockerfile (bare-metal deploy, different base image), remember
  it's a system package, not something `pip install` covers.

## Security hardening (Phase 8)

Beyond what's in `docs/05-security-plan.md`: every response carries baseline security
headers (`X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`,
`Permissions-Policy`, plus HSTS in production only —
`app/middleware/security_headers.py`). Diary/Vault `/unlock` endpoints carry IP-level rate
limiting in addition to the existing per-account lockout, matching `/auth/login`'s pattern
(this was a real gap fixed in Phase 8 — account lockout alone doesn't stop probing across
many different accounts from one IP). `tests/test_security.py` verifies all of this for
real: actual CORS preflight behavior, actual forged/tampered JWTs rejected, SQL injection
payloads in both body and query params, and that `extra="forbid"` on every write schema
means a client can't smuggle a `user_id` field into a request body.

## Performance (Phase 8)

Two real N+1 query patterns found and fixed in this phase: `goal_service.list_goals` was
issuing one query per goal for its contribution total (now a single grouped aggregate
query for all of a user's goals at once), and `report_data_service.yearly_report` was
calling `month_total()` twice per month in a 12-iteration loop (24 queries) instead of one
grouped query per side (2 queries total) — the same fix already correctly in place in
`analytics_service.monthly_analytics`, just not yet applied to reports.

## Real email delivery

Added after the initial 8 phases, closing a gap that had been standing since Phase 1:
OTP codes, password reset tokens, and security alerts (account lockout, password changed)
were only ever printed to the console — genuinely fine for local testing, but it meant the
whole auth flow couldn't be demoed to anyone who wasn't watching the server logs.

`app/services/email_service.py` sends real email via SMTP (`aiosmtplib`), following the
exact same graceful-degradation pattern already established for Gemini: leave `SMTP_HOST`
blank and everything still works, falling back to the console. Configure real SMTP
credentials (Gmail with an App Password, or a free dev inbox like Mailtrap/Ethereal for
testing) and the same code path actually delivers. A broken/misconfigured mail server in
production degrades to "not delivered, logged" rather than 500ing registration for every
user — verified directly in `tests/test_email.py` by mocking `aiosmtplib.send` to raise a
connection error and confirming `POST /auth/register` still returns 201.

Two real dependency bugs were also caught and fixed in the same pass, found while doing a
clean reinstall of `requirements.txt`: a duplicated `google-genai` line pinned to two
conflicting versions (would break `pip install` for anyone starting fresh), and `httpx`/
`pydantic` pinned below versions `google-genai` actually requires — a real conflict that a
warm/cached environment had been silently papering over.

## Real-time live updates (WebSocket)

Added after email delivery. `GET /api/v1/ws?token=<access_token>` — a real WebSocket
endpoint (`app/routers/ws.py`), backed by an in-memory `ConnectionManager`
(`app/services/ws_manager.py`, same documented single-process limitation as the
Diary/Vault unlock store: a real horizontally-scaled deployment would back this with
Redis pub/sub instead). Browsers can't attach an `Authorization` header to a WebSocket
handshake, so the access token travels as a query param — the standard workaround, still
validated exactly like a normal request (same `decode_access_token`, same active-user
check).

Two events are broadcast to a user's open tabs: `notification` (fired from
`notification_service.create_notification` — covers budget alerts, security events, goal
and subscription reminders, since they all already funnel through that one function) and
`transaction` (fired from `expense_service.create_expense` / `income_service.create_income`).
The frontend (`app.js`) opens the connection right after `requireAuth()` confirms a session,
and on a `transaction` event calls whichever of `loadDashboard()` / `loadExpenses()` /
`loadIncomePage()` happens to be defined on the current page — so an expense logged in one
tab shows up live in another open tab, with no polling.

**Two real bugs found and fixed getting this working, both by tracing an actual hang/failure
rather than guessing:**
1. The router, connection manager, and full test suite for this feature already existed —
   but `ws.router` was never registered in `main.py`. The route simply didn't exist; every
   connection attempt failed at the routing layer before the handler even ran, which is why
   adding debug prints inside the handler itself showed nothing.
2. Even after registering the route, the two end-to-end tests that expected a real pushed
   event hung indefinitely. Cause: `ws_manager.manager.send_to_user()` was fully implemented
   and unit-tested in isolation, but nothing in the codebase actually called it —
   `notification_service.create_notification` and both `create_expense`/`create_income`
   were never wired to broadcast. The feature was built in two disconnected halves.

## Project status

**All 8 phases complete, plus real email delivery, a real-time WebSocket layer,
account security features (TOTP 2FA, session management, audit log UI), and scheduled
background jobs.** 193
backend tests passing. Summary by phase: Phase 1 (auth/JWT/OTP/lockout), Phase 2
(expenses/income/categories/dashboard), Phase 3 (budgets/analytics), Phase 4 (goal-based
savings planner with real Python financial math), Phase 5 (AI goal planner/chat/categorization
via Gemini, with graceful degradation when no API key is configured, plus a from-scratch
Financial Health Score), Phase 6 (Diary/Vault with real Argon2id + AES-256-GCM/Fernet
encryption, Receipt OCR via real Tesseract), Phase 7 (Reports as real PDF/Excel/CSV,
Notifications wired into real trigger points, Subscriptions), Phase 8 (security headers,
N+1 fixes, security-specific test coverage, deployment hardening documented above), plus
real SMTP email delivery and live WebSocket updates (see `docs/06-websockets.md`) — an
already-open dashboard/expenses/income tab now updates itself when a new transaction or
notification arrives, instead of only on manual refresh — and account security features
(see `docs/07-account-security.md`): TOTP 2FA with encrypted-at-rest secrets and backup
codes, active session listing/revocation, an authenticated password-change flow, and a
per-user audit log UI; and background jobs (see `docs/08-background-jobs.md`) that
convert due subscriptions into real expenses, run budget/goal alert checks on a schedule
rather than only on page load, and send a weekly spending digest.

Known gaps, documented rather than silently absent: AI-insight notifications aren't
auto-generated from `AIInsight` rows yet; the Diary/Vault unlock store and the WebSocket
`ConnectionManager` are both single-process in-memory state (documented in their own
files) — a real production scaling constraint, not just a note.
