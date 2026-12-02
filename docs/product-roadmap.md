# Product roadmap: Smart Start, Accountability, Clarity

Last updated: 2026-12-01 · Baseline: `4bd09f6`

This document turns the product vision into implementable definitions. It records
what each idea means, what is explicitly out of scope, how it adapts to the code
that exists today, and in which order it should ship. GitHub issues are created
from these definitions.

## Product principles

1. **Offline-first.** The training loop, onboarding and progress diary work with no
   network and no AI key. A missing server never blocks a session.
2. **AI is an enhancer, not a dependency.** AI output is optional, validated twice
   (server + client) and always has a deterministic fallback.
3. **Safety before novelty.** Generated programs obey the same exercise catalog,
   progression rules and safety bounds as hand-built programs.
4. **Privacy by default.** Body metrics and photos stay on the device. Photos never
   leave the device unless the user explicitly exports or opts into sync.
5. **Simplicity.** One primary action per screen, progressive disclosure, and plain
   language available to anyone who wants it.
6. **Bilingual and accessible.** English/Spanish, kg/lb, large touch targets and
   screen-reader labels are acceptance criteria, not polish.
7. **Backward compatible.** Existing users, local data and v1 backups keep working
   after every phase.

## 1. Smart Start — goal-based onboarding and program generation

### Problem

Onboarding only collects a name, unit and optional body weight, then drops every
user into the same seeded 3-day powerbuilding program. Goal, experience, available
days, equipment and time budget are ignored, so the first plan often does not fit
the person.

### Definition

A short, goal-branching onboarding wizard that captures the minimum context needed
to build a fitting program, then produces a personalized `TrainingProgram`.

- **Goal branches:** build muscle (hypertrophy), build strength (powerlifting),
  change body composition (fat loss or weight gain).
- **Body-composition branch** asks direction (lose/gain), target weight and a
  sustainable rate.
- **Follow-ups by branch:**
  - Hypertrophy: priority muscles, free-weight vs machine preference.
  - Strength: current or estimated squat/bench/deadlift maxes, optional meet date,
    weakest lift.
  - Body composition: cardio preference and deficit/surplus tolerance.
  - All branches: experience level, training days per week (2–6), session length
    (30/45/60/90 min), equipment (full gym / home basics / barbell only), pain or
    injury areas.
- **Generation is two-tier:**
  1. A deterministic, pure-Dart generator (default, offline). It selects a program
     archetype, days, exercises, sets and starting loads from the answers.
  2. An optional AI refinement when the coach server is configured. The model
     proposes a structured program; the server validates it against the catalog
     and safety bounds; the app re-validates and clamps before applying. On any
     failure the deterministic program is used silently.
- **Review before apply:** the user sees days, exercises and weekly frequency and
  can edit the result immediately with the existing program editor.

### Non-goals

Medical, nutritional or calorie advice; macro tracking; AI-generated videos; form
analysis; automatic meet peaking beyond a template.

### Success criteria

- A new user reaches a valid, editable program in under 90 seconds.
- The flow works with airplane mode enabled.
- Existing users are never forced to change programs.
- Generated programs pass the same engine tests as seeded programs.

### Adaptation notes

- `OnboardingScreen` is replaced by a multi-step wizard; the current preview of the
  fixed seed is removed.
- `ProgramSeed.powerbuilding()` is kept as the fallback and as the "restore default"
  program, not as the mandatory first program.
- `ProgramTemplates` gains goal/experience metadata and a hypertrophy archetype;
  the existing 5/3/1, GZCLP and block templates remain available.
- `AppSettings` (or a new `OnboardingProfile` value object persisted with settings)
  stores goal, sub-goal, experience, days, minutes, equipment, target weight, rate
  and lift maxes.
- The AI program endpoint is additive: `/v1/coach/plan` (per-session) is unchanged.

## 2. Accountability and progress diary

### Problem

The app tracks sessions, but not the things that keep people training: body change,
visual proof of progress, and a nudge when motivation drops.

### Definition

A local progress diary plus a motivation layer.

- **Body log:** weight (kg canonical), optional waist/body-fat, date and note; quick
  add from Home/History; line chart with trend and rate of change.
- **Progress photos:** front/side/back pose, date and optional note; local file
  storage with metadata in the database; timeline and side-by-side compare.
- **Motivation engine (deterministic):** combines the user's own data — weight
  trend, estimated-1RM PRs, streak, adherence, readiness band and check-in
  motivation — into one short, specific encouragement message. No LLM required.
  It is shown at check-in when motivation/energy is low and on Home after a miss.
- **Skip-aware re-engagement:** opt-in tone (friendly / cheeky) for notifications
  after missed planned days, in the spirit of Duolingo. Cancelled automatically
  when the user trains.
- **Guardrails:** never comment negatively on appearance or weight; base nudges on
  consistency and strength; maximum one nudge per day and three per week; stop after
  three consecutive ignored nudges; respect quiet hours; one-tap disable.

### Non-goals

A social feed, public sharing, cloud photo storage by default, calorie tracking,
medical interpretation of measurements, body-shaming copy.

### Success criteria

- A weight entry and a photo can each be added in under 20 seconds.
- Motivation messages reference at least one real data point (trend, PR, streak or
  adherence) and never invent one.
- Nudge opt-out is under 10% and every nudge can be disabled from the notification
  settings screen.
- Backups round-trip body metrics; photo handling is explicit and documented.

### Adaptation notes

- Extends the existing notification service and reminder settings added in #12;
  the current weekday reminders stay.
- Adds stores `body_metrics` and `progress_photos`; bumps the local database schema
  and the backup schema to v2 with tolerant v1 import.
- The existing backup/export feature (#14) is extended, not replaced.
- Streak/adherence can reuse `historyProvider` and `WeeklyStats`; no server needed.
- Accounts/sync (#11) must include the new entities when it ships.

## 3. Clarity — frictionless UX and adaptive terminology

### Problem

The core loop is good but still technical and dense for beginners, and every user
sees the same vocabulary regardless of experience.

### Definition

Two coordinated changes:

1. **UX simplification pass.** Fewer taps to start a check-in, one primary action
   per screen, summary-first plan view, one-thumb set logging, progressive
   disclosure of advanced check-in fields, grouped settings, and empty/offline
   states that always offer a next step.
2. **Adaptive terminology.** An `ExperienceLevel` captured at onboarding drives a
   terminology mode:
   - **Advanced:** standard terms (`RPE`, `e1RM`, `top set`, `back-off`, `deload`,
     `AMRAP`).
   - **Beginner/returning:** plain language ("how hard it felt (1–10)", "estimated
     max", "hardest set", "lighter follow-up sets", "easier recovery week", "as many
     reps as possible").
   The user can override the mode in Settings. Terms live in one EN/ES map so no
   screen hardcodes a technical label.
3. **Beginner guidance.** Dismissible inline help for RPE, e1RM, deload and rest,
   shown only in plain mode and only for the first sessions.

### Non-goals

A glossary page users must read, XP/level gamification, changing the training math,
hiding data from advanced users.

### Success criteria

- A new user can start a session in three taps or fewer from app open.
- A beginner-mode user can explain RPE and e1RM after the inline help.
- No user-facing technical term is hardcoded outside the terminology map.
- Advanced mode is visually identical to today's terminology.

### Adaptation notes

- Adds `ExperienceLevel` and `TerminologyMode` to settings/onboarding.
- Replaces hardcoded labels in check-in, plan view, workout, summary, history and
  coach with terminology lookups.
- The program editor's existing EN/ES strings are migrated into the same map.
- No change to the underlying engines or contract.

## Priority roadmap

| Phase | Milestone | Issues | Why this order |
|---|---|---|---|
| Now | v0.2 Smart Start | profile model → generator + goal templates → wizard → AI refinement → regenerate safety | Personalization is the biggest product gap and it unblocks the experience field used by Clarity. Deterministic generation ships first so offline behavior is preserved. |
| Next | v0.3 Accountability | weight log → motivation engine → skip-aware nudges → progress photos → backup v2 | Retention work reuses the existing notifications and local history; backup v2 must land with the first new persisted data. |
| Later | v0.4 Clarity | terminology layer → UX simplification → beginner guidance | Needs the experience level from v0.2 and benefits from the new progress screens. |

### Recommended execution order

1. `OnboardingProfile` + settings migration (no UI change).
2. Deterministic program generator + goal-aware templates.
3. Multi-step onboarding wizard against the generator.
4. Optional AI program generation endpoint + client.
5. Regenerate/retake flow with manual-edit safety.
6. Body log + repository + chart.
7. Motivation engine + check-in/Home surfaces.
8. Skip-aware tone settings + notification scheduling.
9. Progress photos + compare view.
10. Backup schema v2 (with 6 and 9).
11. Terminology layer + settings.
12. UX simplification pass.
13. Beginner guidance.

### Parallel and blocked work

- Accounts/sync (#11) can start after v0.2 but must include the onboarding profile
  and v0.3 diary entities.
- Wearables (#15) can feed the motivation engine later; no dependency now.
- AI program refinement is blocked by a working LLM provider in deployments, but
  the deterministic path is always available.

## Cross-cutting acceptance gates

- `dart analyze --fatal-infos`, `flutter analyze --fatal-infos`, unit/widget tests
  and the CI pipeline stay green.
- New core engines are pure Dart with unit tests; generated programs are covered by
  contract-style fixtures shared with the server.
- Every new string exists in English and Spanish; accessibility labels are added.
- Database and backup migrations are tested in both directions where possible.
- No API keys, photo bytes or body data appear in logs.
- Documentation (`docs/architecture.md`, `docs/data-model.md`, `docs/ai-coach.md`,
  README) is updated in the same PR as the behavior.

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| AI proposes an unsafe or unknown program | Restrict to a server-side exercise catalog, clamp loads/sets, validate shape, always fall back to the deterministic generator. |
| Photo storage bloats backups or leaks | Copy files into the app directory, store metadata only, exclude photos from JSON by default with an explicit export option, document web limits. |
| Notification fatigue | Caps, quiet hours, cancellation on training, tone setting, one-tap disable, tests for the schedule. |
| Terminology sprawl | Single source map with a completeness test; lint/review rule against hardcoded terms. |
| Migration breaks existing users | Additive settings fields with defaults, callback-compatible JSON parsing, v1 backup import tests. |
| Goal mismatch after life changes | "Retake onboarding" and regenerate with replace/keep preview. |
