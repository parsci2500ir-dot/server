#!/usr/bin/env bash
set -euo pipefail
if [[ ${EUID} -ne 0 ]]; then echo "Run as root." >&2; exit 1; fi
if [[ ! -f /etc/homeserver.conf ]]; then echo "Run scripts/01-base.sh first." >&2; exit 1; fi
. /etc/homeserver.conf

if ! mountpoint -q /srv; then
  echo "/srv is not a mount point. Stop: verify the separate /srv partition in /etc/fstab before deploying Docker." >&2
  exit 1
fi

ADMIN_UID="$(id -u "$ADMIN_USER")"
ADMIN_GID="$(id -g "$ADMIN_USER")"
install -d -m 0755 /opt/homeserver
install -d -o "$ADMIN_UID" -g "$ADMIN_GID" -m 0750 /srv/appdata/syncthing /srv/appdata/uptime-kuma /srv/appdata/portainer /srv/data/sync
install -d -m 0711 /srv/docker
install -m 0644 "$(dirname "$0")/../compose.yaml" /opt/homeserver/compose.yaml
cat >/opt/homeserver/.env <<EOF2
PUID=${ADMIN_UID}
PGID=${ADMIN_GID}
TZ=Europe/Berlin
EOF2
chmod 0600 /opt/homeserver/.env

cd /opt/homeserver
docker compose pull
docker compose up -d
docker compose ps
