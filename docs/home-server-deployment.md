# Home-server deployment and local AI trial

Status: **in progress** — specs captured (#43) and Compose stack implemented locally
(#44); local AI wiring #45–#48 pending · Milestone:
**v0.2.1 Home Server + Local AI** · Epic: **#42**

Issues: **#43** model profile → **#44** Compose stack → **#45** local AI wiring →
**#46** phone access → **#47** phone-ready app → **#48** operations runbook.

This track is intentionally **higher priority than the future product phases**
(v0.3 Accountability, #30–#34, and v0.4 Clarity, #35–#37). The goal is to get the
existing optional Coach API running on the owner's Ubuntu home server with a small
local Ollama model, reachable from the owner's phone, so the app can trial local AI
before building the next product features.

## What this is and is not

**In scope**

- Run the existing FastAPI Coach API (`server/coach_api`) on the Ubuntu home server.
- Run a small local instruct model with Ollama alongside it, on a private Docker
  network.
- Put a trusted HTTPS endpoint in front of the API for the owner's phone, without
  opening public ports.
- Configure the phone app (Settings → AI coach) to use that endpoint and token.
- Prove both AI paths with the local model:
  - per-session coaching plan (`POST /v1/coach/plan`);
  - onboarding program refinement (`POST /v1/coach/program`).
- Document install, update, security and recovery steps.

**Out of scope for this trial**

- Public internet exposure, public domains or Cloudflare/Tailscale Funnel for this API.
  Tailscale tailnet only. The existing Nginx Proxy Manager / Tailscale Funnel setup
  stays untouched for its current services.
- Fine-tuning or training a custom model.
- A GPU-heavy production AI platform; a small model is enough to validate the flow.
- PostgreSQL / plan cache. The Coach API stays stateless for the trial
  (`DATABASE_URL` empty).
- Changing the offline-first behavior. The deterministic generator and offline coach
  remain the default; stopping the home server must never block training.
- v0.3 Accountability / v0.4 Clarity features.

## Architecture

```text
Owner's Android phone
  StrongSense app + Tailscale app
        │
        │ HTTPS, trusted certificate, tailnet only
        │ https://<host>.<tailnet>.ts.net:8443
        ▼
Ubuntu home server (ThinkCentre M600 Tiny, Braswell, 8 GB RAM)
  Tailscale Serve (HTTPS reverse proxy on an alternate port, tailnet only)
        │
        │ http://127.0.0.1:8080
        ▼
  Docker: coach-api  (published only on 127.0.0.1:8080)
        │
        │ internal Compose network, no host port
        ▼
  Docker: ollama  →  qwen2.5:1.5b (tentative; fallback qwen2.5:0.5b)
```

Existing server stack: **Ubuntu Server (kernel 7.0.0-48-generic), Docker + Portainer,
Uptime Kuma, Nginx Proxy Manager, Tailscale (+ Funnel)**. This plan adds one Compose
project and one Tailscale Serve listener; it does not reconfigure Portainer, Nginx
Proxy Manager, Funnel or Uptime Kuma.

**Why Tailscale Serve**

- The app is configured with an HTTP(S) base URL and sends a bearer token. Native
  Android builds should not depend on insecure cleartext HTTP.
- Tailscale is already running on the server, and Tailscale Serve gives the Ubuntu host
  a stable `*.ts.net` HTTPS URL with a trusted certificate reachable only from devices
  on the owner's tailnet.
- No router port forwarding and no public TLS certificate management are required.
- The phone can use the same URL on home Wi-Fi and cellular data.
- Nginx Proxy Manager commonly owns host ports 80/443. Use a separate Tailscale Serve
  HTTPS port such as **8443** (or verify which port is free) so this trial does not
  collide with it. If the owner later prefers NPM, that can be a follow-up behind the
  same bearer token; the trial keeps the API tailnet-only.

**Fallback if Tailscale Serve is not usable:** a LAN-only HTTPS setup (for example
Caddy with a locally trusted certificate) is possible, but it is not recommended
because it is not reachable away from home and requires installing a trust root on the
phone. See #46.

## Hardware profile (captured, #43)

Owner-provided specs:

| Item | Value | Notes |
|---|---|---|
| Machine | Lenovo ThinkCentre M600 Tiny | Mini PC / Tiny (1 L), external 65 W adapter, very low 24/7 power |
| CPU | Intel Pentium Braswell (J3710 or N3700) | 4 cores / 4 threads, ~1.6 GHz base, turbo ~2.4–2.64 GHz, TDP 6.5 W, `x86_64` |
| CPU features | No AVX/AVX2 expected on Braswell | Confirm with `lscpu`; run the Ollama no-AVX/portable runtime check before relying on Ollama |
| RAM | 8 GB DDR3L-1600 | Maximum supported by the machine; only one SO-DIMM slot. Existing services (Docker, Portainer, NPM, Uptime Kuma, Tailscale) consume part of this. |
| GPU | Intel HD Graphics 405 (integrated) | No CUDA and not useful for this LLM trial. CPU-only; disable GPU flags. |
| Storage | m.2 128 GB + 2× 512 GB HDD available | Confirm free space where Docker stores volumes. Model is ~1–2 GB; use the m.2 if it has room, otherwise place the Ollama volume on a 512 GB HDD. |
| Network | Gigabit Ethernet (Realtek) + optional Wi-Fi | Ethernet preferred for stability. No router port forwarding. |
| OS | Ubuntu Server, kernel `7.0.0-48-generic` | Existing server; keep it on the current Ubuntu LTS/update channel. |
| Existing runtime | Docker + Portainer | Deploy the new Compose project via CLI or as a Portainer stack. |
| Existing services | Uptime Kuma, Nginx Proxy Manager, Tailscale (+ Funnel) | Leave existing configs untouched. Use Tailscale Serve on a separate HTTPS port (e.g. 8443) to avoid NPM 80/443 conflicts. Funnel stays off for the Coach API. |
| Phone | Android | Tailscale Android app + a StrongSense APK (debug for first trial; release after #47 adds `INTERNET` permission). |
| Trial preference | Basic local AI, low risk | Prefer a small responsive model over maximum quality; deterministic fallback remains available. |

No secrets, public IPs or account identifiers should be added to this table.

## Current repo and server facts and gaps found during planning

These are inputs for the implementation issues:

- `server/coach_api/Dockerfile` already builds a non-root Python 3.12 image, exposes
  `8080`, and has a `/health` healthcheck. There is no Compose stack yet.
- `server/coach_api/app/config.py` supports an OpenAI-compatible local provider, but
  `_is_local_url` recognizes only `localhost`, `127.0.0.1`, `0.0.0.0` and `::1`.
  A Compose hostname such as `http://ollama:11434/v1` is **not** treated as local, so
  either a dummy `LLM_API_KEY=local-ollama` is supplied or local-URL detection is
  extended. The first trial plans to use a dummy key; see #44/#43.
- The app already has Settings → AI coach (enable, base URL, token, Test connection)
  and sends the token to plan/program endpoints.
- `apps/strongsense/android/app/src/main/AndroidManifest.xml` has **no `INTERNET`
  permission**; only the debug/profile manifests have it. A release APK would fail to
  reach the server until #47 adds it to the main manifest. The debug APK can be used
  for the first Android trial because its manifest includes the permission.
- `GET /health` is public and does not validate the bearer token. The app's
  "Test connection" uses `/health`, so a wrong token can display "Connected" until
  the first plan/program call. #47 addresses or documents this.
- Current app timeouts: plan request 25 s per attempt (two attempts); program request
  20 s. Server default LLM budget: 20 s, max 120 s. The 4-core Braswell CPU is
  low-power and may take longer than these budgets for a full structured answer;
  benchmark first and coordinate timeout changes in #45/#47 if needed.
- `scripts/smoke_coach.py` currently tests `/v1/coach/plan` only; #45 extends smoke
  tooling to cover `/v1/coach/program` too.
- `COACH_API_TOKEN` is optional in code but will be **mandatory** for this deployment.
  No public endpoint should be left unauthenticated.
- Existing server services: Docker + Portainer, Uptime Kuma, Nginx Proxy Manager and
  Tailscale (+ Funnel). The Coach API should not replace or reconfigure them.

## Local AI model profile (captured in #43)

Hardware reality: **CPU-only 4-core Braswell, 8 GB RAM, x86_64, no CUDA**. The
host also runs Docker/Portainer, Nginx Proxy Manager, Uptime Kuma and Tailscale, so
leave memory headroom for those services and run one model at a time.

### Recommended first-trial profile

| Role | Candidate | Quantization | Approx. disk | Why |
|---|---|---|---|---|
| Primary | `qwen2.5:1.5b` (verify current Ollama tag; Qwen 3.5 0.8B/2B are acceptable successors after benchmarking) | Q4_K_M | ~1 GB | Best small-model structure/accuracy balance in public local JSON tests; fits 8 GB |
| Fallback / faster trial | `qwen2.5:0.5b` (or current ≤0.8B instruct equivalent) | Q4_K_M | ~0.4–0.6 GB | Lower memory and much faster on Braswell; lower field accuracy, but fine for first connectivity/flow smoke |
| Optional comparison | `llama3.2:1b` or `gemma3:1b` | Q4/Q8 | ~0.8–1.5 GB | Benchmark alternatives only if the Qwen candidates fail structured JSON; do not keep multiple models loaded |

Selected defaults for the first Compose environment:

- CPU-only (no GPU reservation block); `LLM_TIMEOUT_SECONDS=120` (server cap) and
  `LLM_MAX_TOKENS=2048` as starting benchmark values.
- `OLLAMA_NUM_PARALLEL=1`, `OLLAMA_KEEP_ALIVE=5m` so the model unloads when the app
  is idle; leave at least ~2 GB free for the existing host services.
- Keep the model in a named Docker volume. Prefer the m.2 if it has free space;
  otherwise use one of the 512 GB HDDs and expect slower cold loads.
- Set `LLM_BASE_URL=http://ollama:11434/v1` with the dummy
  `LLM_API_KEY=local-ollama` (Ollama ignores the header). Do not use a real key.
- **CPU instruction check:** Ollama's current Linux builds ship multiple CPU variants
  and select an unoptimized variant when AVX/AVX2 are absent, but Braswell is old and
  must be tested. If the Ollama container exits with an illegal instruction or is
  unusably slow, switch the local runtime to a CPU-portable `llama.cpp` server image
  (OpenAI-compatible `/v1/chat/completions`) or build it with AVX disabled. The Coach
  API only needs an OpenAI-compatible base URL, so this fallback does not change the
  app contract.

### Latency and timeout expectations

This is a 6.5 W 4-core CPU. Expect prompt processing and generation to be the main
risk, not RAM: a 1.5B Q4 model may take tens of seconds to return a structured plan,
and longer for a multi-day program proposal. The app's current budgets are 25 s per
plan attempt (two attempts) and 20 s for a program request. Therefore:

- Benchmark both `/v1/coach/plan` and `/v1/coach/program` on the actual J3710/N3700
  before deciding the final model (#45).
- Target: keep total latency under 20–30 s for the plan and under the agreed program
  budget if possible.
- If 1.5B exceeds the budgets, either fall back to the 0.5B class for the trial or
  implement a local-model timeout profile in #45/#47 (raise `planTimeout` /
  `programTimeout`, avoid an unnecessary second local retry, and document the
  values). Do not blindly retry slow local requests.
- Small models may occasionally fail the strict program JSON schema; the server's
  repair retry and the app's deterministic fallback are expected to handle this.
  Record the fallback rate as part of the #45 trial.

Exact selected model tags, checksums, measured latency and any timeout changes must
be recorded in the runbook (#48).

## Implementation plan

### Phase 1 — Specs and model profile (#43) — captured

Completed in #43:

1. Hardware profile recorded above (ThinkCentre M600 Tiny, Braswell J3710/N3700,
   8 GB DDR3L, CPU-only, m.2 128 GB + 2× 512 GB HDD, Android phone).
2. Primary/fallback candidates chosen: `qwen2.5:1.5b` → `qwen2.5:0.5b` (Q4_K_M),
   with exact tag/benchmark confirmation in #45.
3. CPU-only Ollama settings and expected latency/timeout risk documented above;
   timeout changes deferred until measured in #45/#47.
4. Compose local-URL behavior resolved for the trial: `http://ollama:11434/v1` plus
   dummy `LLM_API_KEY=local-ollama`; optional code cleanup can replace the dummy key
   later.

Remaining model work is implementation validation in #45, not further planning.

### Phase 2 — Compose stack (#44) — implemented

Files added:

```text
deploy/home-server/
  compose.yaml
  .env.example
  pull-model.sh
  README.md (quick start, Portainer notes and CPU fallback snippet)
```

Services implemented:

- `coach-api`
  - build context `../../server/coach_api` (existing Dockerfile)
  - `env_file: .env`
  - `restart: unless-stopped`
  - ports: `127.0.0.1:${COACH_HOST_PORT:-8080}:8080` **only** (never `0.0.0.0`)
  - `/health` healthcheck; depends on Ollama being healthy
  - shares the internal Compose network with Ollama
- `ollama`
  - pinned `ollama/ollama:0.40.22`
  - `restart: unless-stopped`
  - named volume `ollama_data` for `/root/.ollama`
  - **no published host port** (internal network only)
  - CPU-only: no GPU reservation block (Intel HD Graphics 405 is not used)
  - `OLLAMA_NUM_PARALLEL=1`, `OLLAMA_KEEP_ALIVE=5m`, `OLLAMA_HOST=0.0.0.0:11434`
  - healthcheck uses `ollama list` against loopback inside the container
- Model bootstrap: `deploy/home-server/pull-model.sh` (reads `LLM_MODEL` from
  `.env`, optional model argument, warns on placeholder token).
- CPU compatibility fallback: README documents how to replace the `ollama` service
  with a CPU-portable `llama.cpp` `llama-server` + GGUF on the same internal network
  and point `LLM_BASE_URL` at it. Actual Braswell compatibility is verified on the
  server in #45.

Existing server stack integration:

- **Supported deployment path: `docker compose` CLI** from the repository checkout
  (`cd deploy/home-server`). This keeps the local build context and the untracked
  `.env` working. Portainer remains untouched; README documents the Portainer
  Git-stack caveat and environment-variable handling if the owner later chooses it.
- Do not replace or reconfigure Portainer, Nginx Proxy Manager, Uptime Kuma or
  Tailscale.
- Validate host port 8080 is free before binding; if it is occupied, set another
  `COACH_HOST_PORT` loopback port and update the Tailscale Serve target accordingly.
- Keep secrets in the gitignored `.env`; never put them in the Compose file.
- The model volume may live on the m.2 if there is free space; otherwise point the
  Ollama volume/bind mount at a 512 GB HDD. Confirm with `df -h` before pulling.

`.env.example` shape (no real secrets):

```dotenv
APP_ENV=production
COACH_HOST=0.0.0.0
COACH_PORT=8080
COACH_HOST_PORT=8080
COACH_API_TOKEN=replace-with-openssl-rand-hex-32
ALLOWED_ORIGINS=
MAX_REQUESTS_PER_MIN=30

LLM_PROVIDER=openai_compatible
LLM_BASE_URL=http://ollama:11434/v1
LLM_MODEL=qwen2.5:1.5b
LLM_API_KEY=local-ollama
LLM_TIMEOUT_SECONDS=120
LLM_MAX_TOKENS=2048
LLM_TEMPERATURE=0.4

DATABASE_URL=
```

Notes:

- `COACH_API_TOKEN` must be generated with `openssl rand -hex 32` (or equivalent) and
  stored only in the gitignored `.env` on the server. It is copied into the app's
  Settings → AI coach → Access token field.
- `LLM_API_KEY=local-ollama` is a dummy value to satisfy the current container-host
  local-URL check; Ollama ignores it. It is not a real secret.
- Leave `DATABASE_URL` empty; the Coach API is stateless for the trial.
- `ALLOWED_ORIGINS` is only needed if the phone uses the web PWA. For the native APK,
  leave empty and see #46.

Validation commands (run locally during #44; repeat on the Ubuntu host):

```bash
cd deploy/home-server
cp .env.example .env
# set a real COACH_API_TOKEN and adjust COACH_HOST_PORT/LLM_MODEL in .env
docker compose config >/dev/null
docker compose up -d
docker compose ps
curl -sS "http://127.0.0.1:${COACH_HOST_PORT:-8080}/health"
bash pull-model.sh
docker compose exec -T ollama ollama list
```

Local validation in #44 confirmed: config resolves, the API and Ollama containers
start healthy, the API is published only on loopback, Ollama has no host port,
unauthorized plan requests return 401, authorized requests with a token work, and a
marker in `ollama_data` survives an Ollama container restart. Actual Ubuntu/Braswell
model pull, CPU compatibility and existing-service checks remain to be run on the
home server (#45/#48).

### Phase 3 — Local AI wiring and smoke tests (#45)

1. Pull the selected model into the Ollama volume and confirm it is listed/loaded.
2. Confirm `/health` reports `llmConfigured: true`, the provider/model, and no keys.
3. Run the plan smoke test with the token and confirm `source: llm`:
   ```bash
   python scripts/smoke_coach.py \
     --base-url http://127.0.0.1:8080 \
     --token "$COACH_API_TOKEN" \
     --timeout 60
   ```
4. Extend smoke tooling to send `docs/contract/program-request.example.json` to
   `/v1/coach/program` and validate `source: llm`, the catalog-only proposal and the
   response envelope. Run it with the same token.
5. Tune `LLM_TIMEOUT_SECONDS`, `LLM_MAX_TOKENS`, keep-alive, model choice and any
   timeout coordination if the local model is slow or fails structured JSON.
6. Verify auth: missing/wrong bearer token returns 401 for both endpoints; `/health`
   stays public.
7. Verify failure behavior: stopping Ollama / using an invalid model yields the
   expected 503/fallback behavior and the app keeps its deterministic output.

Acceptance: both endpoints return **200 with `source: llm`** from the local model
within the agreed latency budget, and the token-protected smoke paths are documented.

### Phase 4 — Phone access with Tailscale HTTPS (#46)

Tailscale is already installed on the server (with Funnel); the Android phone will join
the owner's tailnet. Recommended path (tailnet only, no Funnel for this service):

1. Confirm the server and Android phone are signed into the same tailnet. Enable
   MagicDNS and HTTPS certificates in the tailnet admin console if not already enabled
   (required for a trusted `*.ts.net` URL and already needed by Funnel). Disable key
   expiry for the server node if appropriate for a home lab.
2. Keep the Compose API published on `127.0.0.1:8080` only.
3. Expose it through Tailscale Serve on a separate HTTPS port so it does not collide
   with Nginx Proxy Manager on host 80/443; verify the exact syntax for the installed
   version, for example:
   ```bash
   sudo tailscale serve --bg --https=8443 8080
   sudo tailscale serve status
   ```
   Expected URL shape: `https://<host>.<tailnet>.ts.net:8443` (certificate handled by
   Tailscale). If 8443 is also occupied, choose another free HTTPS port.
4. From the Android phone on cellular data (Tailscale connected), open
   `https://<host>.<tailnet>.ts.net:8443/health` and confirm `200`.
5. From a non-tailnet device, confirm the API is not reachable and no router port
   forwarding exists. Ollama must never be proxied.
6. Leave the existing Nginx Proxy Manager proxy hosts and Tailscale Funnel configs
   untouched. If the owner later wants NPM/public-domain access, it is a separate
   follow-up behind the same bearer token; do not enable Funnel for the Coach API in
   this trial.
7. If the phone uses the web PWA instead of the APK, set
   `ALLOWED_ORIGINS=https://<host>.<tailnet>.ts.net:8443` in `.env` and restart the API.
   The native Android APK does not use browser CORS.
8. Document firewall checks (UFW inbound: SSH as needed, no public 8080/11434) and
   basic Tailscale device/ACL management.

### Phase 5 — Phone-ready app connection (#47)

1. Add `<uses-permission android:name="android.permission.INTERNET"/>` to
   `apps/strongsense/android/app/src/main/AndroidManifest.xml`.
2. Build/install the Android app:
   - Android debug APK already includes `INTERNET` via
     `android/app/src/debug/AndroidManifest.xml`, so it is the fastest first trial.
   - For a durable personal build, add a release APK step/instructions (signing
     handled locally; never commit keystores/keys).
   - iOS is not part of this trial (owner is Android); Tailscale HTTPS remains the
     recommended pattern if iOS is added later.
3. Configure the app: Settings → AI coach → enable, base URL
   `https://<host>.<tailnet>.ts.net:8443`, access token from `.env`, then Test
   connection.
4. Address the `GET /health`/token gap: either add an authenticated lightweight
   check used by Test connection or clearly document that the first plan/program call
   verifies the token. Do not silently report success for a wrong token.
5. End-to-end checks on the phone:
   - AI disabled → fully offline local experience unchanged.
   - Check-in with AI enabled → plan backed by the local model (`source: llm`).
   - Onboarding “Improve with AI” → valid refined program, or silent deterministic
     fallback on any model/server failure.
   - Stop the Compose stack → app falls back offline.
6. If the Braswell CPU exceeds app timeouts, apply coordinated timeout changes with
   tests (consider avoiding a second local retry and documenting new budgets) and
   update the plan/runbook.

### Phase 6 — Operations, security and recovery runbook (#48)

The runbook (in this document or a linked `docs/home-server-operations.md`) must cover:

- Docker Engine / Compose plugin / Tailscale install and `systemctl enable` expectations.
  Docker and Tailscale already exist on this server; verify service enablement rather
  than reinstalling/reconfiguring existing stacks.
- Portainer integration: document whether the stack is deployed via CLI or Portainer
  stack, and how to update its environment variables without exposing secrets.
- Optional existing Uptime Kuma monitor for `GET /health` through the tailnet URL or
  host network; do not monitor or expose Ollama.
- Generate and rotate `COACH_API_TOKEN`; update the phone app after rotation.
- Compose commands: `up -d`, `down`, `restart`, `logs`, `ps`, `pull`/rebuild.
- Auto-start after reboot: Docker service enabled + `restart: unless-stopped` +
  Tailscale service enabled.
- Resource checks on the 8 GB host: `docker stats`, free RAM/disk, existing services
  (NPM, Uptime Kuma, Portainer, Tailscale) stay healthy; model weight line.
- Ollama model pull/update/remove, disk usage, one-model-at-a-time policy; CPU-only
  flags and Braswell fallback notes.
- Smoke-test commands for `/health`, plan and program (with token).
- Security checklist:
  - API bound to `127.0.0.1`; no public 8080/11434.
  - Tailscale Serve on an alternate HTTPS port only; no Funnel or NPM route for the
    Coach API in this trial. Existing NPM/Funnel services stay untouched.
  - UFW rules documented; SSH access constrained.
  - Token mandatory; `/health` public but contains no keys.
  - No secrets in git, Docker image, logs or issue descriptions.
  - CORS only if PWA; otherwise `ALLOWED_ORIGINS` empty.
  - Rate limit left at default (`MAX_REQUESTS_PER_MIN=30`).
  - Containers run non-root; Compose file contains no real secrets.
- Backup/recovery:
  - Back up `.env` and Compose file securely (password manager/encrypted storage).
  - Model volume can be re-pulled; API rebuild is reproducible from the repo.
  - No training data is stored by the Coach API for the trial; optional Postgres cache
    is disabled.
  - If the server is down, the app remains usable offline; restart stack, re-pull
    model, rotate token if compromised, and re-run smoke tests.
- Troubleshooting: 401 (token), 503/timeouts (model/Ollama), OOM/slow model, disk
  full, Tailscale unreachable, certificate/URL issues, Docker port conflicts.

## Acceptance checklist (epic #42)

- [x] Hardware profile and primary/fallback model are documented in this file (#43).
- [ ] Compose stack starts on Ubuntu: API on `127.0.0.1:8080`, Ollama internal only,
      both restart automatically, model persists in a volume (#44).
- [ ] `/health` reachable from the phone over HTTPS on the tailnet from cellular data,
      with no public port forwarding (#46).
- [ ] Missing/wrong bearer token returns 401 for plan and program; correct token works.
- [ ] A real check-in produces `source: llm` from the local model (#45/#47).
- [ ] Onboarding “Improve with AI” returns a valid program proposal, or silently keeps
      the deterministic program on failure (#45/#47).
- [ ] Stopping the server leaves the app fully usable offline and deterministic (#47).
- [ ] Phone build/install/settings steps and Android `INTERNET` permission are fixed
      and documented (#47).
- [ ] Operations, security, backup and recovery runbook is complete and commands were
      exercised on the Ubuntu host (#48).
- [ ] No secrets are committed, logged or baked into images.

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| Small CPU model is too slow or fails JSON | Start with `qwen2.5:1.5b` Q4, fall back to `qwen2.5:0.5b`; limit output tokens, `OLLAMA_NUM_PARALLEL=1`, keep-alive 5m; measure and tune timeouts (#43/#45). |
| Ollama exits on Braswell (no AVX/AVX2) | Verify Ollama's unoptimized CPU variant first; if unsupported, run a CPU-portable `llama.cpp` server with a small GGUF behind the same OpenAI-compatible base URL (#44/#45). |
| 8 GB RAM pressure with existing services | One small model, no GPU, no Postgres cache, avoid parallel models, check `docker stats`/free memory; keep host services healthy (#44/#48). |
| Nginx Proxy Manager owns host 80/443 | Put Tailscale Serve on a separate HTTPS port (e.g. 8443), leave NPM/Funnel untouched; verify the chosen port is free (#46). |
| Local model hangs and app waits | Existing client/server timeouts and deterministic fallback remain; measure p95 and tune or reduce model size (#45/#47). |
| Container hostname `ollama` treated as remote | Use dummy `LLM_API_KEY=local-ollama` or extend local-URL detection; documented in #43/#44. |
| Android release APK cannot use network | Add `INTERNET` to main manifest in #47; debug APK is the immediate trial path. |
| Public exposure of an unauthenticated API | Tailscale tailnet-only for Coach API, no Funnel route, API bound to localhost, mandatory bearer token, UFW documented; existing Funnel/NPM services unchanged. |
| Wrong token looks “connected” | Address Test connection auth behavior in #47. |
| Model volume/disk fills server | Choose small model, keep volume on m.2 if free or one of the 512 GB HDDs, document model cleanup and disk checks, one model at a time. |
| Home server outage blocks training | Offline-first app and deterministic coach/generator remain the default; deploy is enrichment only. |
| Smart Start / roadmap changes are uncommitted | Commit/PR the current working tree before starting deployment implementation; plan doc is additive. |

## Decisions captured

1. **Server specs received** — Lenovo ThinkCentre M600 Tiny, Braswell J3710/N3700,
   4 cores, 8 GB RAM, CPU-only, m.2 128 GB + 2× 512 GB HDD, Ubuntu Server 7.0.0-48,
   Docker + Portainer, Uptime Kuma, Nginx Proxy Manager, Tailscale (+ Funnel).
2. **Phone** — Android. First trial uses a debug APK (already has `INTERNET`); #47
   adds the main-manifest permission and a release build path.
3. **Remote access** — tailnet-only Tailscale Serve on a free HTTPS port (default
   recommendation: 8443) to coexist with Nginx Proxy Manager. Existing Funnel/NPM
   configs stay untouched; the Coach API is not exposed via Funnel in this trial.
4. **Model profile** — primary `qwen2.5:1.5b` Q4_K_M, fallback `qwen2.5:0.5b`
   Q4_K_M (exact current tags and benchmark confirmation in #45); CPU-only; one
   model at a time; no GPU flags.
5. **Runtime fallback** — if Ollama cannot run acceptably on Braswell without AVX,
   use a CPU-portable `llama.cpp` server with a small GGUF behind the same
   OpenAI-compatible API contract.
6. **Scope** — owner-only tailnet access; no accounts/multi-device sync (#11), no
   public API, no fine-tuning; deterministic offline behavior remains the default.

## Remaining decisions / follow-ups discovered during implementation

- Actual measured latency and fallback rate on the J3710/N3700; decide whether to
  keep 1.5B or trial 0.5B and whether to change app timeouts (#45/#47).
- Whether to replace the dummy `LLM_API_KEY` with a small change to local-URL
  detection (optional cleanup; not required for the trial).
- Whether the user wants a future Nginx Proxy Manager public route, which would need
  a separate security review; out of scope for this deployment.
- Where to place the Ollama volume if the m.2 128 GB disk is tight (prefer m.2 first,
  otherwise a 512 GB HDD).
