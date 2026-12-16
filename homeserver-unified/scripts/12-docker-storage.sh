#!/usr/bin/env bash
# OPTIONAL migration, ported from the v2 kit: move an existing Docker
# data-root to /srv/docker and cap container log size. Only needed when
# adopting this kit on a host where Docker already stored data under its
# old root (a fresh install via 02-docker.sh never needs this).
# Rollback on failure: daemon.json is restored and docker restarted.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
need_cmd docker
need_cmd jq
need_cmd rsync
mountpoint -q /srv || die "/srv is not a mount point; refusing an unsafe data-root."
install -d -m 0710 /srv/docker /etc/docker /etc/systemd/system/docker.service.d
OLDROOT="$(docker info --format '{{.DockerRootDir}}')"
[[ -n "$OLDROOT" && "$OLDROOT" == /* ]] || die "DockerRootDir is not a valid path."
CFG=/etc/docker/daemon.json
TMP="$(mktemp)"
CONFIG_WRITTEN=0
DOCKER_STOPPED=0
BACKUP_CONFIG=""
cleanup() {
  status=$?
  rm -f "$TMP"
  if (( status != 0 )); then
    if (( CONFIG_WRITTEN )); then
      if [[ -n "$BACKUP_CONFIG" ]]; then cp -a "$BACKUP_CONFIG" "$CFG"; else rm -f "$CFG"; fi
      systemctl daemon-reload || true
    fi
    if (( DOCKER_STOPPED )); then systemctl restart docker.service || systemctl start docker.service || true; fi
  fi
}
trap cleanup EXIT
if [[ -s "$CFG" ]]; then
  jq -e 'type == "object"' "$CFG" >/dev/null || die "Existing daemon.json is not valid JSON."
  BACKUP_CONFIG="$CFG.backup.$(date +%Y%m%d%H%M%S)"
  cp -a "$CFG" "$BACKUP_CONFIG"
  jq '. + {"data-root":"/srv/docker", "log-driver":"local", "log-opts":{"max-size":"10m","max-file":"3"}}' "$CFG" > "$TMP"
else
  jq -n '{"data-root":"/srv/docker", "log-driver":"local", "log-opts":{"max-size":"10m","max-file":"3"}}' > "$TMP"
fi
if [[ "$OLDROOT" != /srv/docker ]] && [[ -d "$OLDROOT" ]] && [[ -n "$(find "$OLDROOT" -mindepth 1 -print -quit)" ]]; then
  if [[ -n "$(find /srv/docker -mindepth 1 -print -quit)" ]]; then
    die "/srv/docker is not empty and the current Docker root also has data; automatic migration stopped."
  fi
  systemctl stop docker.service
  DOCKER_STOPPED=1
  rsync -aHAX --numeric-ids "$OLDROOT"/ /srv/docker/
fi
install -m 0644 "$TMP" "$CFG"
CONFIG_WRITTEN=1
cat > /etc/systemd/system/docker.service.d/10-homeserver-storage.conf <<'UNIT'
[Unit]
RequiresMountsFor=/srv
UNIT
systemctl daemon-reload
systemctl restart docker.service
NEWROOT="$(docker info --format '{{.DockerRootDir}}')"
[[ "$NEWROOT" == /srv/docker ]] || die "Unexpected DockerRootDir: $NEWROOT"
DOCKER_STOPPED=0
log "Docker data-root is /srv/docker and log caps are in place."
