# Data model

All weights are stored in **kilograms** (canonical) and converted for display.
Dates are stored as `YYYY-MM-DD`; timestamps as ISO-8601 UTC.
Enums use their snake_case `wire` value on disk and on the wire.

## Entities

### Training program

```json
{
  "id": "program-powerbuilding-3day",
  "name": "Powerbuilding 3-Day",
  "isDefault": true,
  "days": [
    {
      "id": "day-2",
      "title": "Bench & Upper Body",
      "focus": "upper",
      "exercises": [
        {
          "id": "ex-bench",
          "name": "Bench Press",
          "role": "main",
          "setTargets": [
            { "reps": 5, "repsMax": null, "loadKg": 75.0, "rpeCap": null }
          ]
        }
      ]
    }
  ]
}
```

- `role`: `main` | `variation` | `accessory`.
- `setTargets`: one entry per prescribed set; repeats encode straight sets,
  `repsMax` encodes a range such as 15–20, and `loadKg: null` marks machine or
  bodyweight accessories.

Generated Smart Start programs use `program-gen-<goal>-<days>d-<minutes>m-<equipment>`
as the program id, `gen-day-*` day ids and
`gen-ex-<day>-<slot>-<catalogId>` exercise ids. The embedded catalog id keeps pain
guidance and max derivation working without adding a new persisted field. AI proposals
always use the catalog ids directly. Catalog ids are defined once in Dart
(`ExerciseCatalog`) and mirrored by the server (`app/program_catalog.py`); the shared
fixture is [`contract/program-catalog.json`](contract/program-catalog.json).

### Check-in

```json
{
  "sleepQuality": 4,
  "sleepHours": 7.5,
  "energy": 3,
  "motivation": 4,
  "soreness": 2,
  "stress": 2,
  "painAreas": ["shoulder"],
  "painSeverity": 4,
  "timeAvailableMin": 60,
  "bodyWeightKg": 82.5,
  "notes": ""
}
```

- `sleepQuality`, `energy`, `motivation`, `soreness`, `stress`: 1–5.
- `painSeverity`: 0–10; `painAreas` from `lower_back`, `knee`, `shoulder`, `elbow`,
  `wrist`, `hip`, `other`.
- `timeAvailableMin`: 10–240.

### Readiness report (computed, not persisted)

```json
{
  "score": 69,
  "band": "amber",
  "components": {
    "sleep": 75,
    "energy": 50,
    "stress": 75,
    "soreness": 75,
    "motivation": 75
  }
}
```

The app also keeps `advice` and `appliedCaps` in memory for the explainability UI;
they are not part of the wire contract.

### Session

```json
{
  "id": "session-1763072400123456",
  "dayId": "day-2",
  "date": "2026-11-14",
  "startedAt": "2026-11-14T14:00:00.000Z",
  "status": "completed",
  "checkIn": { "...": "CheckIn" },
  "setLogs": [
    {
      "exerciseId": "ex-bench",
      "setIndex": 0,
      "targetReps": 5,
      "targetLoadKg": 76.0,
      "reps": 5,
      "loadKg": 76.0,
      "rpe": 8,
      "completed": true,
      "skipped": false,
      "notes": ""
    }
  ],
  "notes": "Felt strong",
  "completedAt": "2026-11-14T15:05:00.000Z",
  "sessionRpe": 8.0
}
```

- `status`: `planned` | `in_progress` | `completed`. Only `in_progress` sessions are
  offered as "resume" on the home screen.
- A `SetLog` is unique by `(exerciseId, setIndex)`.
- Missing reps are derived: `completed && reps < targetReps && !skipped`.

### Session summary (computed at finish)

```json
{
  "sessionId": "session-1763072400123456",
  "dayId": "day-2",
  "date": "2026-11-14",
  "totalVolumeKg": 1425.0,
  "setsCompleted": 4,
  "setsPlanned": 4,
  "avgRpe": 8.25,
  "sessionRpe": 8.0,
  "missedSets": 1,
  "durationMin": 50,
  "perLift": [
    {
      "exerciseId": "ex-bench",
      "exercise": "Bench Press",
      "topSetKg": 75.0,
      "topSetReps": 5,
      "topSetRpe": 8.0,
      "e1rmKg": 87.5,
      "volumeKg": 1425.0,
      "setsCompleted": 4,
      "setsPlanned": 4,
      "missedSets": 1
    }
  ]
}
```

- Volume = Σ `loadKg × reps` over completed sets.
- e1RM uses Epley (`load × (1 + reps / 30)`, reps capped at 12 for accuracy).
- Duration = `completedAt − startedAt` in minutes.

### Coach plan

The wire shape is defined in [`contract/contract.md`](contract/contract.md).
Persisted as `{ "generatedAt": "...", "plan": { ...CoachPlan } }` under the session id
when a workout starts, and under the stable key `latest` as soon as a check-in plan is
generated (so the Coach tab and Home teaser can show it before the workout starts).

### Onboarding profile (Smart Start)

Stored inside `AppSettings.onboardingProfile`; `null` until the wizard completes.
Existing users whose v1 settings only have `onboardingComplete: true` get a synthesized
legacy profile (`strength`, `intermediate`, 3 days, 45 min, full gym) without touching
their current program.

```json
{
  "goal": "hypertrophy",
  "bodyCompositionDirection": null,
  "experience": "intermediate",
  "daysPerWeek": 4,
  "sessionMinutes": 60,
  "equipment": "full_gym",
  "targetWeightKg": null,
  "rateKgPerWeek": null,
  "liftMaxKg": { "squatKg": 140.0, "benchKg": 100.0, "deadliftKg": 180.0 },
  "priorityMuscles": ["chest", "back"],
  "equipmentPreference": "machines",
  "weakestLift": null,
  "painAreas": ["knee"],
  "meetDate": null,
  "completedAt": "2026-12-02T09:30:00.000Z",
  "generatedProgramId": "program-gen-hypertrophy-4d-60m-full_gym",
  "generatedProgramHash": "6f2a1c0d9b3e4f77"
}
```

- `goal`: `hypertrophy`, `strength` or `body_composition`.
- `bodyCompositionDirection`: `lose`/`gain`, required only for body composition.
- `experience`: `beginner`, `intermediate` or `advanced`.
- `daysPerWeek`: 2–6; `sessionMinutes`: 30, 45, 60 or 90.
- `equipment`: `full_gym`, `home_basics` or `barbell_only`.
- `priorityMuscles`: at most four; `equipmentPreference`: `free_weights`, `machines` or
  `no_preference`; `weakestLift`: `squat`, `bench`, `deadlift` or `overhead_press`
  (strength only).
- `generatedProgramId`/`generatedProgramHash`: the last program the generator applied.
  A regeneration compares the active program against these to warn before discarding
  manual edits. The hash is a stable FNV-1a fingerprint of `TrainingProgram.toJson()`.

### Settings

```json
{
  "unit": "kg",
  "language": "en",
  "increments": {
    "benchKg": 2.5,
    "squatKg": 5.0,
    "deadliftKg": 5.0,
    "accessoryKg": 2.5
  },
  "deloadPolicy": "every_fourth_week",
  "coachEnabled": false,
  "coachBaseUrl": "http://127.0.0.1:8080",
  "theme": "system",
  "onboardingComplete": true,
  "onboardingProfile": { "...OnboardingProfile..." },
  "userName": "Mario",
  "bodyWeightKg": 82.5,
  "remindersEnabled": false,
  "reminderHour": 18,
  "reminderMinute": 0,
  "reminderWeekdays": [1, 3, 5],
  "restNotificationsEnabled": true,
  "quietHoursEnabled": false,
  "quietStartHour": 22,
  "quietEndHour": 7
}
```

Reminders are local-only. `reminderWeekdays` uses `DateTime.monday`..`sunday` (1..7).
If the reminder time falls inside the quiet window, no training reminder is scheduled;
the rest-timer notification uses a separate channel and is unaffected by quiet hours.

## Sembast stores

| Store | Key | Notes |
|---|---|---|
| `settings` | `app` | Single record |
| `programs` | `default` | Seeded on first launch |
| `sessions` | session id | Sorted by `startedAt` string |
| `coach_plans` | session id / `latest` | Latest plan shown in the Coach tab |

`meta.schemaVersion` is reserved for migrations; v0.1 is version 1. Repository reads
are defensive: a corrupt record is skipped instead of crashing the history.

## Backup format

Settings → Data exports a versioned JSON snapshot:

```json
{
  "format": "strongsense.backup",
  "schemaVersion": 1,
  "exportedAt": "2026-11-26T18:04:52.598Z",
  "settings": { "...AppSettings..." },
  "program": { "...TrainingProgram..." },
  "sessions": [ { "...Session..." } ],
  "coachPlans": [ { "key": "latest", "generatedAt": "...", "plan": { "...CoachPlan..." } } ]
}
```

`BackupDocument.decode` validates `format`, `schemaVersion`, unique session ids and
unique coach-plan keys before any repository is touched. Import offers two modes:

- **Merge** keeps the current settings and program and unions sessions/plans by id/key,
  keeping the newest record on conflict (`completedAt`/`startedAt` for sessions,
  `generatedAt` for plans).
- **Replace** uses the backup for settings, program, sessions and coach plans.

CSV export flattens sessions to one row per set (UTF-8 BOM, CRLF, RFC 4180 escaping),
which opens directly in Excel or Google Sheets.

## Program template state

A template program stores the training maxes and the current week:

```json
"template": {
  "templateId": "5_3_1",
  "week": 1,
  "trainingMaxKg": {
    "ex-squat": 75.0,
    "ex-bench": 75.0,
    "ex-deadlift": 80.0,
    "ex-ohp": 40.0
  }
}
```

The days are materialized for `week`. After a completed session the app rebuilds the
program for the next week/lift. A custom program has no `template` object and is never
advanced automatically. Switching templates leaves the `sessions` store untouched, so
history is preserved.

## Derived data (not stored)

- **Personal records**: best e1RM per exercise across completed sessions
  (`RecordsCalculator`).
- **Weekly stats**: sessions and volume in the last 7 days.
- **Next day**: the program day after the most recent completed session.
- **Block week**: the template state's week when the program is a template, otherwise
  `(completed sessions ÷ program days) + 1`; used for the week-4 deload.
- **Next targets**: `ProgressionEngine.nextTopLoads` recomputed from the finished session.
