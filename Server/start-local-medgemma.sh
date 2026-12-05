#!/usr/bin/env bash
set -euo pipefail

# Turnkey launcher for Stethoscore with local MedGemma 2 (free instant tier:
# 40 questions / 40 cards / 10 cases) + optional paid Gemini 4 Neon orchestrator
# & parallel Gemini 3.5 Flash-Lite workers.
#
# Usage:
#   ./Server/start-local-medgemma.sh
#   MEDGEMMA_MODEL=medgemma2 PORT=8080 ./Server/start-local-medgemma.sh
#   PAID_GEMINI_API_KEY=... ./Server/start-local-medgemma.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MEDGEMMA_MODEL="${MEDGEMMA_MODEL:-medgemma2}"
OLLAMA_HOST_URL="${OLLAMA_HOST_URL:-http://127.0.0.1:11434}"
PORT="${PORT:-8080}"

if ! command -v ollama >/dev/null 2>&1; then
  if command -v docker >/dev/null 2>&1; then
    echo "Ollama CLI not found locally; starting Docker Compose MedGemma 2 stack..."
    exec docker compose -f "${SCRIPT_DIR}/docker-compose.local-medgemma.yml" up --build
  fi
  echo "Error: Neither 'ollama' nor 'docker' is installed." >&2
  echo "Install Ollama from https://ollama.com/download (or Docker) and re-run this script." >&2
  exit 1
fi

OLLAMA_PID=""
cleanup() {
  if [[ -n "${OLLAMA_PID}" ]]; then
    kill "${OLLAMA_PID}" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

if ! curl --silent --fail "${OLLAMA_HOST_URL}/api/tags" >/dev/null 2>&1; then
  echo "Starting local Ollama daemon on ${OLLAMA_HOST_URL}..."
  OLLAMA_KEEP_ALIVE="${OLLAMA_KEEP_ALIVE:-30m}" \
  OLLAMA_NUM_PARALLEL="${OLLAMA_NUM_PARALLEL:-2}" \
  OLLAMA_CONTEXT_LENGTH="${OLLAMA_CONTEXT_LENGTH:-8192}" \
  OLLAMA_MAX_LOADED_MODELS="1" \
    ollama serve >/tmp/stethoscore-ollama.log 2>&1 &
  OLLAMA_PID=$!
  for _ in $(seq 1 30); do
    if curl --silent --fail "${OLLAMA_HOST_URL}/api/tags" >/dev/null 2>&1; then
      break
    fi
    sleep 1
  done
fi

if ! curl --silent --fail "${OLLAMA_HOST_URL}/api/tags" >/dev/null 2>&1; then
  echo "Error: Ollama did not start cleanly. Check /tmp/stethoscore-ollama.log." >&2
  exit 1
fi

if ! ollama list | awk '{print $1}' | grep -qx "${MEDGEMMA_MODEL}\(:latest\)\?"; then
  echo "Pulling ${MEDGEMMA_MODEL} into local Ollama..."
  ollama pull "${MEDGEMMA_MODEL}"
fi

echo "Starting Stethoscore Study Server on http://0.0.0.0:${PORT}"
echo "  Free tier (instant): local ${MEDGEMMA_MODEL} @ ${OLLAMA_HOST_URL}/v1 (limits: 40 questions / 40 cards / 10 cases)"
if [[ -n "${PAID_GEMINI_API_KEY:-${GEMINI_API_KEY:-}}" ]]; then
  echo "  Paid tier: ${PAID_ORCHESTRATOR_MODEL:-gemini-4-neon} orchestrator -> ${PAID_PARALLEL_WORKERS:-6}x parallel ${PAID_WORKER_MODEL:-gemini-3.5-flash-lite} -> ${PAID_REVIEW_MODEL:-gemini-4-neon} reviewer"
else
  echo "  Paid tier: not configured (set PAID_GEMINI_API_KEY or GEMINI_API_KEY to enable Neon + parallel 3.5 Flash-Lite)"
fi

export PORT
export LOCAL_LLM_BASE_URL="${LOCAL_LLM_BASE_URL:-${OLLAMA_HOST_URL}/v1}"
export LOCAL_LLM_MODELS="${LOCAL_LLM_MODELS:-${MEDGEMMA_MODEL}}"
export FREE_INSTANT_MODE="${FREE_INSTANT_MODE:-on}"
export FREE_MAX_QUESTIONS="${FREE_MAX_QUESTIONS:-40}"
export FREE_MAX_CARDS="${FREE_MAX_CARDS:-40}"
export FREE_MAX_CASES="${FREE_MAX_CASES:-10}"

exec node "${SCRIPT_DIR}/server.mjs"
