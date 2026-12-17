#!/usr/bin/env bash
# Pull the local model into the Compose Ollama volume.
#
# Usage (from deploy/home-server, or anywhere):
#   bash pull-model.sh            # uses LLM_MODEL from .env
#   bash pull-model.sh qwen2.5:0.5b
#
# The Ollama volume persists across `docker compose restart` and
# `docker compose down` (use `down -v` only when you intentionally want to wipe it).
set -euo pipefail

cd "$(dirname "$0")"

if [[ ! -f .env ]]; then
  echo "Missing .env. Copy .env.example to .env and set COACH_API_TOKEN first." >&2
  exit 1
fi

if grep -q '^COACH_API_TOKEN=replace-with-openssl-rand-hex-32' .env; then
  echo "Warning: COACH_API_TOKEN is still the placeholder. Generate one with: openssl rand -hex 32" >&2
fi

model="${1:-}"
if [[ -z "$model" ]]; then
  model="$(grep -E '^LLM_MODEL=' .env | tail -n 1 | cut -d= -f2- | tr -d '\r')"
  model="${model%\"}"
  model="${model#\"}"
fi
if [[ -z "$model" ]]; then
  echo "LLM_MODEL is not set in .env (or pass a model tag as the first argument)." >&2
  exit 1
fi

echo "Pulling ${model} into the Ollama volume..."
docker compose exec -T ollama ollama pull "${model}"
echo "Models now in the Ollama volume:"
docker compose exec -T ollama ollama list
