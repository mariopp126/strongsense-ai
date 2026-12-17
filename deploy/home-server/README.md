# StrongSense home-server stack (Coach API + local AI)

Compose stack for the StrongSense home-server deployment (epic #42, milestone
**v0.2.1 Home Server + Local AI**). It runs:

- `coach-api` — the existing FastAPI service, built from `server/coach_api`, published
  **only on `127.0.0.1:${COACH_HOST_PORT:-8080}`**;
- `ollama` — a pinned `ollama/ollama:0.40.22` container with **no host port**, reachable
  only on the internal Compose network, serving a small local model on the CPU;
- a persistent named volume `ollama_data` for downloaded model weights.

Full implementation/deployment plan: [`../../docs/home-server-deployment.md`](../../docs/home-server-deployment.md).

Target host from #43: Lenovo ThinkCentre M600 Tiny (Braswell J3710/N3700, 4 cores,
8 GB RAM, CPU-only) running Ubuntu Server, Docker + Portainer, Uptime Kuma, Nginx
Proxy Manager and Tailscale (+ Funnel). **This stack does not change any of those
existing services.**

## Files

| File | Purpose |
|---|---|
| `compose.yaml` | `coach-api` + `ollama` + internal network + named model volume |
| `.env.example` | Safe template; copy to `.env` and never commit the real `.env` |
| `pull-model.sh` | Pull `LLM_MODEL` from `.env` into the `ollama_data` volume |
| `README.md` | This quick start, Portainer/fallback notes |

## Quick start (Ubuntu, from the repository root)

```bash
cd deploy/home-server

# 1. Create the local environment file and set a real bearer token.
cp .env.example .env
openssl rand -hex 32        # put this value in COACH_API_TOKEN=... in .env
# Edit .env as needed: COACH_HOST_PORT, LLM_MODEL, LLM_TIMEOUT_SECONDS, ...

# 2. Confirm the loopback port is free (change COACH_HOST_PORT if it is not).
ss -ltnp | grep ':8080'

# 3. Validate and start the stack.
docker compose config >/dev/null
docker compose up -d
docker compose ps
curl -sS "http://127.0.0.1:${COACH_HOST_PORT:-8080}/health"

# 4. Pull the local model into the named volume (first run downloads ~1 GB).
bash pull-model.sh
docker compose exec -T ollama ollama list

# 5. Smoke-test the plan endpoint with the bearer token (from repo root).
cd ../..
python scripts/smoke_coach.py \
  --base-url "http://127.0.0.1:${COACH_HOST_PORT:-8080}" \
  --token "$COACH_API_TOKEN" \
  --timeout 120
```

`docker compose config` may print interpolated secrets from `.env`; do not paste its
output into issues/screenshots.

Expected `/health` after startup: `"status": "ok"`, `"llmConfigured": true`, and a
provider entry using `openai_compatible` with the configured `LLM_MODEL`. The model is
only downloaded by `pull-model.sh`; a failed model pull does not prevent the API from
starting, but plan/program calls will fail until the model is available.

## Daily commands

```bash
cd deploy/home-server

docker compose ps                 # status and health
docker compose logs -f coach-api  # API logs
docker compose logs -f ollama     # local model logs
docker compose up -d --force-recreate coach-api  # apply .env changes (restart does not reload env_file)
docker compose up -d              # apply compose/env changes
docker compose down               # stop stack; keeps the ollama_data volume
# docker compose down -v         # stop and delete the model volume (re-pull needed)
```

Model downloads persist in `ollama_data` across `down`/`up` and container restarts.
Back up `.env` securely; model weights can be re-pulled.

## Security notes

- **Never publish 8080 or 11434 on `0.0.0.0`.** The API port mapping is intentionally
  loopback-only; give the phone access through Tailscale Serve on an alternate HTTPS
  port (see #46 / the plan), not a public port or Funnel route.
- `COACH_API_TOKEN` is mandatory for `/v1/coach/plan` and `/v1/coach/program`; `/health`
  is public but contains no keys. Generate with `openssl rand -hex 32`; rotate it and
  update the phone app if it leaks.
- `LLM_API_KEY=local-ollama` is a **dummy value** (not a secret). It exists only
  because the current config treats non-localhost hosts like `http://ollama:11434/v1`
  as requiring an API key; Ollama ignores the header. Do not replace it with a real
  provider key.
- `.env` is gitignored. Do not commit it, bake it into images, or paste it into logs.
- Keep the existing Nginx Proxy Manager / Tailscale Funnel / Uptime Kuma services
  untouched. Optional Uptime Kuma monitor: use the tailnet `/health` URL or host
  networking; never monitor Ollama externally.

## Portainer note

The supported deployment path for this stack is **`docker compose` CLI** from the
repository checkout, because the image is built from the local context
`../../server/coach_api` and the real `.env` is intentionally untracked. Existing
Portainer remains untouched and can still inspect the resulting containers/volumes.

If you prefer to deploy through Portainer as a Git-backed stack, remember that
`compose.yaml` uses `env_file: .env`: a Portainer Git stack will not include the
gitignored `.env`, so it must be provisioned in/alongside the stack directory (or the
stack adapted carefully) before startup. Never commit `.env`. The CLI path above is
the tested/supported one for this repository.

## CPU compatibility fallback (Braswell without AVX/AVX2)

Ollama is pinned to `0.40.22` and current Linux builds ship CPU variants including an
unoptimized path. Still verify on the actual J3710/N3700:

```bash
cd deploy/home-server
docker compose logs ollama
docker compose exec -T ollama ollama list
```

If Ollama fails with an **illegal instruction** or is unusably slow on Braswell,
replace the `ollama` service with a CPU-portable `llama.cpp` `llama-server` serving a
small GGUF (Q4_K_M), keeping the same internal-network/OpenAI-compatible contract:

```yaml
llamacpp:
  image: ghcr.io/ggml-org/llama.cpp:server
  restart: unless-stopped
  volumes:
    - ./models:/models:ro
  environment:
    LLAMA_ARG_MODEL: /models/<your-small-model>.gguf
    LLAMA_ARG_HOST: 0.0.0.0
    LLAMA_ARG_PORT: 8080
    LLAMA_ARG_CTX_SIZE: 4096
    LLAMA_ARG_N_PARALLEL: 1
  networks:
    - coach-net
```

Then set `LLM_BASE_URL=http://llamacpp:8080/v1` in `.env` (keep the dummy
`LLM_API_KEY=local-ollama`) and update `coach-api.depends_on` to `llamacpp`. The app
contract does not change. Record the selected runtime/model and measured latency in
the runbook (#48) and local AI validation issue (#45).

## Related issues

- #42 — epic: home-server deployment and local AI trial
- #43 — specs/model profile (closed)
- #44 — this Compose stack
- #45 — Ollama wiring and plan/program smoke tests
- #46 — Tailscale HTTPS phone access
- #47 — Android phone-ready app connection
- #48 — operations, security and recovery runbook
