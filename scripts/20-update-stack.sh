#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
need_cmd docker
need_cmd timeout
[[ -f /opt/homeserver/compose.yaml ]] || die "Stack not deployed. Run scripts/06-deploy.sh first."

PULL_TIMEOUT="${HOMESERVER_PULL_TIMEOUT:-300}"
UP_TIMEOUT="${HOMESERVER_UP_TIMEOUT:-180}"
cd /opt/homeserver

log "Pulling images (timeout ${PULL_TIMEOUT}s)..."
timeout "$PULL_TIMEOUT" docker compose pull || die "pull failed or timed out"
log "Recreating stack (wait ${UP_TIMEOUT}s)..."
docker compose up -d --remove-orphans --wait --wait-timeout "$UP_TIMEOUT" || die "up failed or not ready in time"
if [[ -x /usr/local/sbin/homeserver-docker-user ]]; then
  /usr/local/sbin/homeserver-docker-user || true
fi
docker compose ps
log "Update finished. Review Diun data under /srv/appdata/diun for newer tags."
