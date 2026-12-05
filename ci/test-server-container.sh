#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
image="stethoscore-smoke-$BASHPID"
docker build --tag "$image" Server
container=$(docker run --detach --publish 127.0.0.1::8080 "$image")

cleanup() {
    status=$?
    if (( status != 0 )); then docker logs "$container" >&2 || true; fi
    docker rm --force "$container" >/dev/null || true
}
trap cleanup EXIT

address=$(docker port "$container" 8080/tcp)
health=$(curl --silent --show-error --fail --retry 6 --retry-all-errors --retry-max-time 25 "http://$address/health")
printf '%s\n' "$health"
echo "$health" | node -e '
const health = JSON.parse(require("node:fs").readFileSync(0, "utf8"));
if (health.model !== "gemini-3.5-flash-lite" || health.generationModel !== "gemini-3.5-flash-lite" || health.orchestratorModel !== "gemini-4-neon" || health.reviewModel !== "gemini-4-neon" || health.configured !== false) process.exit(1);'

draft=$(curl --silent --show-error --max-time 5 --write-out '\n%{http_code}' \
    "http://$address/v1/generation-jobs/00000000-0000-0000-0000-000000000000")
[[ "$draft" == $'{"error":"Missing draft access key."}\n401' ]]
echo "Durable generation route returned HTTP 401 without credentials."
