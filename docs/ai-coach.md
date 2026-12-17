# AI coach

The AI layer is **optional enrichment**. The app can plan and run every session
without it. This document explains what the server sends, what it accepts back, and
why the model can never produce an unsafe session.

## Roles

| Layer | Owns | Cannot |
|---|---|---|
| `strongsense_core` (Dart) | Readiness, matrix, deload, progression, substitutions, safety bounds | Call the network |
| Flutter app | Presenting plans, user overrides, local persistence | Trust model output without clamping |
| FastAPI service (Python) | Prompting, provider calls, JSON validation, server-side clamp, optional plan cache | Decide training rules |
| LLM | Wording, prioritisation, extra tips | Change a load beyond the clamp, add exercises, invent a disclaimer |

## Request pipeline

```mermaid
flowchart TD
  A[App builds CoachContext] --> B[Rules engine -> baselinePlan]
  B --> C[POST /v1/coach/plan]
  C --> D{Contract valid?}
  D -- no --> E[400 / 409]
  D -- yes --> F{LLM configured?}
  F -- no --> G[503 llm_not_configured]
  F -- yes --> H[Build prompt]
  H --> I[Call primary provider]
  I -- fail --> J[Call fallback provider]
  J -- fail --> K[Return baseline as rules_fallback]
  I -- ok --> L[Validate JSON]
  L -- invalid --> M[One repair retry]
  M -- still invalid --> K
  L -- valid --> N[Clamp + server disclaimer]
  N --> O[200 with plan + meta]
  K --> O
```

Client behavior: the baseline plan is rendered immediately; the AI request runs in the
background. If it fails, the baseline stays and a non-blocking notice appears. The
client clamps the AI plan again before applying it.

## Program refinement (Smart Start)

`POST /v1/coach/program` is additive and never replaces the deterministic generator.

```mermaid
flowchart TD
  A[Onboarding profile] --> B[Deterministic ProgramGenerator]
  B --> C[Preview day-by-day]
  C --> D{Coach enabled?}
  D -- no --> H[Apply deterministic program]
  D -- yes --> E[POST /v1/coach/program]
  E --> F{Valid catalog-only proposal?}
  F -- no --> G[503 llm_unavailable]
  G --> H
  F -- yes --> I[Server clamps loads to profile maxes]
  I --> J[Client validates ids/equipment and clamps again]
  J -- invalid --> H
  J -- valid --> K[Apply refined program]
```

- Request: `contractVersion`, `locale`, the onboarding `profile`, `catalogVersion` and
  `constraints` (day/exercise/set/load limits).
- Response: `name`, `days[]` with catalog ids, roles and set targets, plus `meta`.
- The server accepts **only** ids from the shared catalog and rejects unknown ids and
  equipment mismatches instead of renaming them. Loads above a supplied squat/bench/
  deadlift max are clamped and reported in `meta.clamped`.
- Proposals are **not cached**. A provider failure, invalid JSON, invalid proposal or
  timeout returns `503`; the app silently keeps the deterministic program and shows a
  non-blocking notice.
- The app's pre-send timeout is 20 seconds and the bearer token is supported.

## What is sent

Structured training data only — no names, emails, device ids, free-text notes or
location:

- Date, block week, unit.
- Program day: exercise ids, names, roles and prescribed sets.
- Check-in: five 1–5 scores, sleep hours, pain areas/severity, time available.
- Readiness: score, band and component scores.
- Last session for that day: classification, top set/RPE/e1RM/missed sets per lift.
- Up to six recent session summaries.
- Personal records.
- Increments and the contract constraints.

Program refinement sends only the onboarding training profile (goal, experience, days,
minutes, equipment, maxes, priorities, pain areas), the catalog version and the limits.
No names or body-weight history are included.

Example payloads: [`contract/coach-request.example.json`](contract/coach-request.example.json)
and [`contract/program-request.example.json`](contract/program-request.example.json).

## Prompt

**System** (server-side, fixed):

- You are an expert strength coach for drug-free powerlifting/powerbuilding.
- Evidence-based, concise, practical; match the requested locale.
- Respect the RPE cap and load/set bounds.
- Never diagnose or treat injuries; when pain is present, prefer substitution or rest.
- Return **only** JSON that matches the provided schema.
- The disclaimer is supplied by the server; do not write your own.

**User**: a compact JSON block with the context, the deterministic baseline plan, and
the task ("improve and explain, stay inside the bounds").

## Output contract

`CoachPlan` v1 (full field table in [`contract/contract.md`](contract/contract.md)):

- `summary`, `readinessExplanation` (≤ 600 chars each).
- `rpeCap` (6.5–9.0 normal, ≤ 7.0 deload).
- `deload` boolean.
- `adjustments[]` — `exerciseId`, `exercise`, `loadDeltaPct`, `setsDelta`,
  `repsHint`, `reason`, optional `substituteWith`.
- `tips[]` — title/body/category.
- `flags[]`.
- `disclaimer` — always replaced with the server constant.

`ProgramProposal` (program contract version 1):

- `name`, optional `notes`.
- `days[]` — `id`, `title`, `focus`, `exercises[]`.
- `exercises[]` — catalog `id`, `name`, `role`, `setTargets[]`.
- `setTargets[]` — `reps` 1–100, optional `repsMax`, optional `loadKg` 0–1000 and
  optional `rpeCap`.
- 2–6 days (must equal the profile day count), 1–8 exercises per day, 0–20 sets per
  exercise, unique day ids and unique exercise ids within a day.

The catalog is defined once in Dart and mirrored by the server. The shared fixture
[`contract/program-catalog.json`](contract/program-catalog.json) is checked by both test
suites.

## Validation and clamping

Applied on the server (`safety.py`) and again on the client (`SafetyBounds.clamp`):

| Rule | Effect |
|---|---|
| Unknown `exerciseId` | Adjustment dropped |
| `loadDeltaPct` | Normal clamp to −10…+5; deload to −40…0; rounded to 0.5 |
| `setsDelta` | −2…+2 |
| `rpeCap` | 6.5…9.0; ≤ 7.0 when deload |
| Pain rule | If `painSeverity ≥ 4` and the lift loads a flagged joint, no positive load delta |
| Deload rule | Forced when block week % 4 == 0, pain ≥ 7, or red readiness |
| Tips | Max 12, title ≤ 80, body ≤ 480 chars |
| Summary/explanation | ≤ 600 chars |
| Flags | Max 8, ≤ 160 chars |
| Disclaimer | Always replaced by the server-owned constant |
| Adjustment count | Max 12 |

The shared fixture [`contract/unsafe-ai-output.example.json`](contract/unsafe-ai-output.example.json)
is loaded by **both** the Dart and Python test suites to prove the two clamps agree.

## Fallback ladder

1. Primary provider (openai-compatible or Anthropic), 2 attempts with backoff.
2. Optional fallback provider, same policy.
3. One JSON repair retry if the model returned text that is not valid JSON.
4. If a baseline plan was supplied, return it as `source: "rules_fallback"` with
   `meta.clamped` / `droppedAdjustments`. The provider failure reason is written to the
   request log as `llmError` and its stable category as `llmErrorCategory` (never to the
   app), so quota/401/timeout problems are not silent.
5. Otherwise `503 llm_unavailable`.

A 429 caused by an exhausted quota (or a `Retry-After` longer than the remaining
budget) is not retried: the retry cannot succeed. Free-tier Gemini keys are limited to
a small number of requests per day; when that limit is reached the service logs the
provider message and uses the deterministic fallback until the quota resets.

The client treats any non-200 response, timeout or invalid body as "AI unavailable"
and keeps its local plan.

For `POST /v1/coach/program` the ladder is shorter by design: there is no server-side
baseline. After the provider ladder and one repair retry, any failure returns
`503 llm_unavailable` and the app keeps its deterministic generated program.

## Providers

`LLM_PROVIDER=openai_compatible` works with any `/chat/completions` endpoint (OpenAI,
DeepSeek, Groq, OpenRouter, Together, Gemini-compatible, Ollama). `LLM_PROVIDER=anthropic`
uses the native Messages API. Both adapters share the same prompt and validation path.
An optional fallback chain is configured with `LLM_FALLBACK_*`.

| Setting | Default | Notes |
|---|---|---|
| `LLM_TIMEOUT_SECONDS` | 20 | Total budget per provider call |
| `LLM_TEMPERATURE` | 0.4 | Enough variation for wording, not for numbers |
| `LLM_MAX_TOKENS` | 4096 | Output cap; reasoning models spend part of it on hidden thinking |

Reasoning models (Gemini 3 "flash", OpenAI o-series, ...) count hidden thinking tokens
against `LLM_MAX_TOKENS`. With the old 900-token default the JSON plan was truncated
(`finish_reason: "length"`) and the service fell back to the offline plan. The adapter
now reports that case explicitly instead of retrying an answer that cannot fit. For
this JSON task the `*-flash-lite` variants are faster and cheaper; they are the
recommended Gemini models.

JSON schema mode is attempted first (`response_format: json_schema`); if the provider
rejects it, the adapter falls back to `json_object` plus a strict instruction.

### Provider diagnostics

Probe the configured key/model without starting the API:

```bash
cd server/coach_api          # install requirements-dev.txt first
python ../../scripts/check_llm.py
python ../../scripts/check_llm.py --json
```

The script sends one tiny request per provider (no JSON schema) and reports a stable
category: `auth_rejected`, `model_not_found`, `rate_limited`, `quota_exceeded`,
`timeout`, `network`, `truncated`, `invalid_response`, `invalid_json`, or
`provider_error`. It never prints the API key. Exit codes: `0` every provider answered,
`1` a provider failed, `2` none configured.

The service logs the same category as `llmErrorCategory` and the provider detail as
`llmError`. The app only receives a safe message such as "The AI provider rejected the
configured API key." — never the key or the raw provider body.

`scripts/smoke_coach.py` fails when the server returns `source: rules_fallback`, so a
broken key/model cannot pass silently. Pass `--allow-fallback` when you intentionally
test the offline path.

Known provider quirks:

- **Gemini (OpenAI-compatible):** use a Gemini API key, not an OAuth token, and prefer
  the `*-flash-lite` model for this JSON task. Full thinking models consume part of
  `LLM_MAX_TOKENS` on hidden reasoning.
- **Groq:** use the exact model id from the Groq console (for example
  `llama-3.3-70b-versatile`); retired ids return `model_not_found`.
- **DeepSeek:** use a DeepSeek API key; an invalid key returns `auth_rejected`.

## Key handling

1. `Copy-Item server/coach_api/.env.example server/coach_api/.env`
2. Fill `LLM_API_KEY` (and optionally the fallback).
3. Or run `scripts/set_keys.ps1`, which prompts without echoing the key.

`.env` is gitignored, CI fails if it is tracked, and the key is never logged. The app
only knows the server URL.

## Privacy & retention

- No user accounts. Coaching plans may be cached server-side in an optional
  PostgreSQL table (`coach_plan_cache`) when `DATABASE_URL` is set; cached entries
  contain only structured training data (no names, emails or device IDs), expire after
  `CACHE_TTL_SECONDS`, and `rules_fallback` responses are never cached. Without
  `DATABASE_URL` nothing is stored server-side.
- Logs contain request id, route, status, provider, model and latency only.
- AI coaching is opt-in in Settings; disabling it sends nothing.
- The payload preview is documented in the README; the exact context is in
  `CoachContext.toJson`.

## Safety

- The disclaimer is injected by the server; model text cannot replace it.
- Severe pain (≥ 7) forces a deload and a stop-the-lift flag on the client.
- The model cannot add exercises that are not in the session, cannot exceed the
  clamp, and cannot write the disclaimer.
- The feature is general training guidance, not medical advice.

## Testing

- Python: `respx` mocks HTTP; tests cover 429/5xx/timeout, malformed JSON, schema
  violations, unknown catalog ids, equipment mismatches, out-of-range loads, load
  clamping, the unsafe fixture, fallback, auth, rate limiting and oversize bodies.
- Dart: `CoachService` tests use fake clients; the unsafe fixture is clamped twice and
  AI program proposals are re-validated before they can replace the generated program.
- Contract tests load the same example files and the shared catalog fixture in both
  languages.

## Known limitations

- Free-text session notes are not sent to the model in v0.1 (privacy-first default).
- A model can still produce weak advice; the clamp guarantees safety, not quality.
- Latency is provider-dependent (typically 1–8 s). Training never waits on it.
