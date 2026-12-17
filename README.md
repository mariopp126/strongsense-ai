<div align="center">
  <img src="docs/screenshots/icon.png" width="96" alt="StrongSense AI icon" />
  <h1>StrongSense AI</h1>
  <p><strong>Powerlifting training that adapts to how you feel.</strong></p>
  <p>
    <a href="https://github.com/mariopp126/strongsense-ai/actions/workflows/ci.yml"><img src="https://github.com/mariopp126/strongsense-ai/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-10B981.svg" alt="MIT License" /></a>
    <img src="https://img.shields.io/badge/Flutter-3.41-02569B?logo=flutter&logoColor=white" alt="Flutter" />
    <img src="https://img.shields.io/badge/FastAPI-Python%203.12-009688?logo=fastapi&logoColor=white" alt="FastAPI" />
  </p>
</div>

StrongSense AI is a **powerbuilding / powerlifting training app** built around the
three competition lifts — **bench press, squat and deadlift** — with the original
3-day program (plus accessories) from the design reference.

It asks how you feel before training, looks at how your last session actually went,
and adjusts the session: load, volume, RPE ceiling, substitutions and a deload when
your body (or your calendar) says so. Coaching tips are **offline-first**; an optional
LLM layer adds richer advice without ever being trusted with the final numbers.

<p align="center">
  <img src="docs/screenshots/home.png" width="180" alt="Home" />
  <img src="docs/screenshots/checkin.png" width="180" alt="Readiness check-in" />
  <img src="docs/screenshots/plan.png" width="180" alt="Today's plan" />
  <img src="docs/screenshots/workout.png" width="180" alt="Live workout" />
  <img src="docs/screenshots/summary.png" width="180" alt="Session summary" />
</p>

## Why StrongSense

Most trackers record what you did. StrongSense decides **what you should do today**:

| Input | What the app does |
|---|---|
| Pre-session check-in (sleep, energy, motivation, soreness, stress, pain, time) | Computes a 0–100 **readiness score** with a green/amber/orange/red band and explains it. |
| How the **last session** went (RPE, missed reps, classification) | Applies the auto-regulation matrix: push, hold, reduce or deload. |
| Pain flags by joint | Holds or reduces load, swaps in a safe variation, and blocks progression on the affected lift. |
| Time available | Trims accessories instead of rushing rest periods. |
| Optional LLM | Adds coaching tips and a second opinion **clamped by deterministic safety bounds**. |

## Smart Start: your first program

New users answer a short, goal-branching wizard: goal (build muscle, build strength,
change body composition), experience, weekly schedule, session length, equipment, pain
areas and the follow-ups for their branch. A **deterministic pure-Dart generator** builds
the first `TrainingProgram` offline from those answers:

- day count and exercise count follow the available days and session length;
- equipment filters a shared exercise catalog (full gym, home basics, barbell only);
- goal and experience change the archetype, reps, sets and starting loads;
- strength uses the supplied maxes and trains the weakest lift first;
- missing maxes use the same conservative starting loads as the seeded program.

The result is editable immediately in the program editor. When the coach server is
configured, onboarding can optionally ask the AI for a refined proposal; the server
validates it, the app validates and clamps it again, and any failure keeps the
deterministic program. The seeded 3-day powerbuilding program is now the fallback and
the "restore default" target rather than the mandatory first program.

## The seeded 3-day program

| Day | Focus | Main lift | Accessories |
|---|---|---|---|
| 1 | Lower body | Squat | Pause squats, leg press, leg extensions, calf raises |
| 2 | Upper body | Bench press | Spoto press, chest-supported rows, lat pulldowns, triceps, curls |
| 3 | Full body | Deadlift | Goblet squats, hamstring curls, DB shoulder press, lateral raises |

Work sets, reps and starting loads are seeded exactly as in the reference design.
Progress is carried forward automatically from what you actually lifted. Restoring the
default program from Settings or resetting the app returns to this plan.

## Program templates

**Settings → Training program → Program template** switches between:

| Template | Structure | Progression |
|---|---|---|
| 5/3/1 | 4 days, weekly 5/3/1 waves | Training maxes increase after the 4-week cycle |
| GZCLP | 4 days, T1 5x3 / T2 3x10 / T3 3x15 | The trained lift's training max increases after a clean session |
| Block periodization | 4 days, volume → intensity → deload | Training maxes increase after the block |

Switching templates keeps every completed session. The program is rebuilt for the
next wave after a session, and the autoregulation/safety clamps still apply on top.
Editing the program in the editor detaches it from its template (so progression cannot
overwrite your changes); reselect the template to reattach.

## Features

- **Smart Start onboarding**: a goal-branching wizard that generates an editable first
  program fully offline, with an optional AI refinement and deterministic fallback.
- **Goal-aware program generation**: hypertrophy, strength and body-composition
  archetypes across 2–6 days, with equipment, session length, experience, priority
  muscles, weakest lift and max inputs. The shared catalog is mirrored by the server.
- **Readiness check-in** with weighted scoring, pain caps and explainable components.
- **Auto-regulation matrix** covering green/amber/orange/red readiness × easy/normal/hard last session.
- **Smart deloads**: week 4, red readiness, severe pain, or repeated hard missed sessions.
- **Pain-aware substitutions** (shoulder, lower back, knee, hip, elbow, wrist).
- **AI coach (optional)**: OpenAI-compatible or native Anthropic, with a server-side proxy, structured output validation and hard safety clamps.
- **Live workout**: set-by-set logging, weight/reps/RPE editing, rest timer, resumable sessions.
- **Session summary**: volume, e1RM, missed sets, duration, PR detection, next-session targets.
- **Training reminders & rest notifications**: local notifications for selected weekdays/times, quiet hours, and rest-timer completion.
- **Program templates**: 5/3/1, GZCLP and block periodization with template-aware progression.
- **Retake and regenerate**: change the training profile or regenerate with a day-by-day preview, manual-edit warning and replace/keep choice.
- **History & progress**: session log plus e1RM line chart and volume bar chart.
- **Local-first**: sembast on device/IndexedDB in the browser; no account required.
- **Mobile + web**: Flutter for Android, iOS and an installable PWA.
- **English + Spanish**, kg/lb, light/dark theme.
- **Material 3 design** carried over from the original React reference (slate + emerald).

## Architecture

```mermaid
flowchart LR
  subgraph Device["Flutter app (Android · iOS · Web)"]
    UI[UI + Riverpod state]
    CORE[strongsense_core<br/>readiness · auto-regulation · progression · safety]
    DB[(sembast<br/>local-first)]
    UI --> CORE
    UI --> DB
  end

  subgraph Server["Optional AI layer"]
    API[FastAPI coach proxy]
    LLM[LLM provider<br/>OpenAI-compatible / Anthropic]
    API --> LLM
  end

  CORE -- rules plan --> API
  API -- validated + clamped plan --> CORE
```

- **The app owns every training decision.** `packages/strongsense_core` is pure Dart and
  always produces a complete plan offline.
- **The server never invents rules.** It builds a prompt from structured training data,
  validates the model's JSON, applies the same safety bounds and returns a plan.
- **AI proposes, rules dispose.** The client re-clamps every AI plan before applying it;
  if the server or network fails, training continues with the offline plan.

Design details are in [`docs/architecture.md`](docs/architecture.md) and the ADRs in
[`docs/adr/`](docs/adr).

## Repository layout

```
.
├── apps/strongsense/          Flutter app (Android, iOS, Web)
├── packages/strongsense_core/ Pure-Dart domain: models, engines, contract codec
├── server/coach_api/          Python 3.12 FastAPI coach proxy
├── docs/                      Architecture, data model, AI/safety, design system, contract, ADRs
├── scripts/                   dev.ps1, set_keys.ps1, smoke_coach.py, check_llm.py, generate_icons.py
└── .github/workflows/ci.yml   Core, app, Android, server and secrets-guard jobs
```

## Getting started

### Prerequisites

| Tool | Version |
|---|---|
| Flutter | 3.50+ (Dart 3.14+) |
| Python | 3.12+ |
| Android SDK / Xcode | only for mobile builds (iOS builds need macOS) |

### 1. Run the app (web)

```powershell
cd apps/strongsense
flutter pub get
flutter run -d chrome --web-port 5173
```

The app works immediately with the offline coach — no server or key required.

### 2. Run the AI coach server (optional)

```powershell
cd server/coach_api
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
Copy-Item .env.example .env
# open .env and add your provider key + model
uvicorn app.main:app --host 127.0.0.1 --port 8080
```

Then in the app: **Settings → AI coach → Enable**, set the URL
(`http://127.0.0.1:8080`) and press **Test connection**.

> Android emulator: the app automatically rewrites `localhost` to `10.0.2.2`.
> Physical device: run the server with `--host 0.0.0.0` and use your LAN IP.

> Home-server deployment with a local Ollama model and phone access over Tailscale is
> planned in [`docs/home-server-deployment.md`](docs/home-server-deployment.md)
> (epic #42).

### 3. Try the coach API directly

```powershell
python scripts/smoke_coach.py --base-url http://127.0.0.1:8080
```

The smoke test fails if the server returns `source: rules_fallback` (the provider
failed); pass `--allow-fallback` only when you intentionally test the offline path.

Probe the configured provider key/model without starting the API:

```powershell
python scripts/check_llm.py
python scripts/check_llm.py --json
```

`check_llm.py` reports `auth_rejected`, `model_not_found`, `quota_exceeded`,
`timeout`, `network` and the other failure categories, and never prints the key.

## AI coach configuration

Keys live **only** in `server/coach_api/.env` (gitignored). The app never sees them.
`scripts/set_keys.ps1` writes the file without echoing the key.

| Variable | Purpose |
|---|---|
| `LLM_PROVIDER` | `openai_compatible` or `anthropic` |
| `LLM_BASE_URL` | Provider base URL |
| `LLM_API_KEY` | Your key |
| `LLM_MODEL` | Model id |
| `LLM_FALLBACK_*` | Optional second provider used when the first fails |
| `COACH_API_TOKEN` | Optional bearer token to protect the proxy |
| `ALLOWED_ORIGINS` | CORS allowlist (defaults to localhost:5173) |
| `MAX_REQUESTS_PER_MIN` | Per-client rate limit (default 30) |
| `DATABASE_URL` | PostgreSQL URL enabling the optional plan cache; empty = in-memory cache only |
| `CACHE_TTL_SECONDS` | Cache entry TTL in seconds; default 86400 (24h), 0 disables expiry |

Ready-to-use `LLM_BASE_URL` values:

| Provider | Base URL |
|---|---|
| OpenAI | `https://api.openai.com/v1` |
| DeepSeek | `https://api.deepseek.com/v1` |
| OpenRouter | `https://openrouter.ai/api/v1` |
| Groq | `https://api.groq.com/openai/v1` |
| Gemini (OpenAI-compatible) | `https://generativelanguage.googleapis.com/v1beta/openai/` |
| Ollama (local) | `http://127.0.0.1:11434/v1` |
| Anthropic (native) | `https://api.anthropic.com` |

## Backup, export and import

**Settings → Data** gives you full ownership of the local data:

- **Export backup (JSON)** — settings, program, sessions and coach plans in one
  versioned `strongsense.backup` file. Web/desktop downloads or saves it; Android/iOS
  opens the system share sheet.
- **Export sessions (CSV)** — one row per set, ready for Excel or Google Sheets.
- **Import backup (JSON)** — validates the whole file first, then lets you **Merge**
  (keep current settings/program, add the newest sessions/plans) or **Replace**
  (use the backup for everything).

The format and conflict rules are documented in
[`docs/data-model.md`](docs/data-model.md#backup-format).

## Testing

```powershell
# Pure-Dart domain core
cd packages/strongsense_core
dart analyze --fatal-infos
dart test

# Flutter app
cd apps/strongsense
flutter analyze --fatal-infos
flutter test

# FastAPI service
cd server/coach_api
.\.venv\Scripts\ruff check .
.\.venv\Scripts\mypy app
.\.venv\Scripts\pytest --cov=app --cov-fail-under=85
```

CI runs the same commands plus `flutter build web --release` and
`flutter build apk --debug` on every push and pull request.

## Safety & privacy

- Every AI plan is validated and **clamped twice** (server and client). See
  [`docs/ai-coach.md`](docs/ai-coach.md) and the shared contract fixtures in
  [`docs/contract/`](docs/contract).
- The app sends only structured training data — no names, emails or device IDs.
- AI coaching is opt-in. Offline coaching is the default and is free.
- **StrongSense AI provides general training guidance, not medical advice.** Stop and
  seek professional care if you feel sharp pain, numbness or a joint gives way.

## Roadmap

The product definition and priority order live in
[`docs/product-roadmap.md`](docs/product-roadmap.md). The current plan:

**Shipped**

- [x] Program editor (custom days, exercises and per-set schemes)
- [x] Program templates (5/3/1, GZCLP, block periodization) with progression
- [x] Session reminders and rest-timer notifications
- [x] Export/import backups and CSV reports
- [x] Optional PostgreSQL plan cache and provider diagnostics
- [x] Smart Start goal-based onboarding (hypertrophy / strength / body composition)
- [x] Offline deterministic program generation from onboarding answers
- [x] Optional AI program refinement with deterministic fallback
- [x] Retake/regenerate flow with a preview and manual-edit warning

**Now — Home-server deployment + local AI trial (v0.2.1)**

Plan: [`docs/home-server-deployment.md`](docs/home-server-deployment.md) · Epic: #42

- [x] Collect home-server specs and choose the local AI model profile (#43)
- [x] Docker Compose stack for Coach API + Ollama on Ubuntu (#44)
- [ ] Wire Ollama and smoke-test plan/program endpoints (#45)
- [ ] Expose the Coach API to the owner's phone over Tailscale HTTPS (#46)
- [ ] Phone-ready coach connection and Android network permission (#47)
- [ ] Home-server operations, security and recovery runbook (#48)

**Then — v0.3 Accountability**

- [ ] Body weight and measurement diary with trend chart
- [ ] Progress photo diary with local storage and compare view
- [ ] Personalized motivation engine driven by the user's own progress
- [ ] Opt-in playful re-engagement nudges with caps and quiet hours
- [ ] Backup schema v2 for the new data

**Later — v0.4 Clarity**

- [ ] Experience-based terminology (plain language vs technical)
- [ ] UX simplification pass for the core training loop
- [ ] Beginner inline guidance

**Parallel**

- [ ] Accounts + multi-device sync (must include the new profile and diary data)
- [ ] Wearable / heart-rate integration (can feed the motivation engine)

## License

[MIT](LICENSE) © 2026 Mario Pucheu.
