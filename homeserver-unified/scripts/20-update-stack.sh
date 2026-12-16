#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
need_cmd docker
need_cmd timeout
[[ -f /opt/homeserver/compose.yaml ]] || die "Stack not deployed. Run scripts/06-deploy.sh first."

# Optional pre-update snapshot: sudo bash scripts/20-update-stack.sh --backup
if [[ "${1:-}" == "--backup" ]]; then
  if [[ -x /usr/local/sbin/homeserver-backup ]]; then
    log "Running a pre-update backup first..."
    /usr/local/sbin/homeserver-backup || die "Pre-update backup failed; nothing was updated."
  else
    die "--backup requested but /usr/local/sbin/homeserver-backup is not installed (run 10-backup.timer.sh)."
  fi
fi

PULL_TIMEOUT="${HOMESERVER_PULL_TIMEOUT:-300}"
UP_TIMEOUT="${HOMESERVER_UP_TIMEOUT:-180}"
cd /opt/homeserver

# Rollback reference: record which image tags/digests are running BEFORE the
# update. On a failed update, pin the old tags in .env and re-run.
UPDATE_LOG_DIR=/var/log/homeserver/updates
install -d -m 0750 "$UPDATE_LOG_DIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
BEFORE="$UPDATE_LOG_DIR/update-$STAMP-before.txt"
{
  echo "update run $STAMP (before)"
  docker compose config --images 2>/dev/null || true
  docker compose ps --format '{{.Name}}\t{{.Image}}\t{{.Status}}' 2>/dev/null || true
} > "$BEFORE" || true
chmod 0640 "$BEFORE" 2>/dev/null || true
log "Pre-update image inventory: $BEFORE"

log "Pulling images (timeout ${PULL_TIMEOUT}s)..."
timeout "$PULL_TIMEOUT" docker compose pull || die "pull failed or timed out"
log "Recreating stack (wait ${UP_TIMEOUT}s)..."
docker compose up -d --remove-orphans --wait --wait-timeout "$UP_TIMEOUT" \
  || die "up failed or not ready in time. Rollback reference: $BEFORE"
if [[ -x /usr/local/sbin/homeserver-docker-user ]]; then
  /usr/local/sbin/homeserver-docker-user || true
fi
{
  echo "update run $STAMP (after)"
  docker compose config --images 2>/dev/null || true
  docker compose ps --format '{{.Name}}\t{{.Image}}\t{{.Status}}' 2>/dev/null || true
} > "$UPDATE_LOG_DIR/update-$STAMP-after.txt" || true
chmod 0640 "$UPDATE_LOG_DIR/update-$STAMP-after.txt" 2>/dev/null || true
docker compose ps
log "Update finished. Review Diun data under /srv/appdata/diun for newer tags."
log "If the new version misbehaves, pin the tags listed in $BEFORE and re-run."
