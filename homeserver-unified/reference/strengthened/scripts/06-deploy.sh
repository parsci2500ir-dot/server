#!/usr/bin/env bash
set -euo pipefail
if [[ ${EUID} -ne 0 ]]; then echo "Run as root." >&2; exit 1; fi
if [[ ! -f /etc/homeserver.conf ]]; then
  echo "Run scripts/01-base.sh first." >&2
  exit 1
fi
. /etc/homeserver.conf

if ! mountpoint -q /srv; then
  echo "/srv is not a mount point. Verify the separate /srv partition in /etc/fstab before deploying." >&2
  exit 1
fi

ADMIN_UID="$(id -u "$ADMIN_USER")"
ADMIN_GID="$(id -g "$ADMIN_USER")"

install -d -m 0755 /opt/homeserver
install -d -o "$ADMIN_UID" -g "$ADMIN_GID" -m 0750 \
  /srv/appdata/syncthing \
  /srv/appdata/uptime-kuma \
  /srv/appdata/portainer \
  /srv/appdata/adguardhome/work \
  /srv/appdata/adguardhome/conf \
  /srv/appdata/vaultwarden \
  /srv/appdata/filebrowser \
  /srv/data/sync
install -d -m 0711 /srv/docker
install -d -m 0750 /srv/backups

install -m 0644 "$(dirname "$0")/../compose.yaml" /opt/homeserver/compose.yaml

# Generate a strong admin token for Vaultwarden if not set
if [[ ! -f /opt/homeserver/.env ]] || ! grep -q '^VAULTWARDEN_ADMIN_TOKEN=' /opt/homeserver/.env 2>/dev/null; then
  VW_TOKEN="$(openssl rand -base64 48 | tr -d '/+=' | head -c 48)"
else
  VW_TOKEN="$(grep '^VAULTWARDEN_ADMIN_TOKEN=' /opt/homeserver/.env | cut -d= -f2-)"
fi

cat >/opt/homeserver/.env <<EOF2
PUID=${ADMIN_UID}
PGID=${ADMIN_GID}
TZ=${TZ:-Europe/Berlin}
VAULTWARDEN_ADMIN_TOKEN=${VW_TOKEN}
# Optional: set after first setup if you put a reverse proxy in front
# VAULTWARDEN_DOMAIN=https://vault.example.com
EOF2
chmod 0600 /opt/homeserver/.env

cd /opt/homeserver
docker compose pull
docker compose up -d
docker compose ps

echo
echo "Vaultwarden admin token (keep it secret):"
echo "  $VW_TOKEN"
echo "  (also stored in /opt/homeserver/.env)"
echo
echo "First-time notes:"
echo "  - Portainer: https://<IP>:9443  → create strong admin"
echo "  - Uptime Kuma: http://<IP>:3001 → create admin"
echo "  - Syncthing: http://<IP>:8384 → set GUI user/password in Actions → Settings"
echo "  - AdGuard Home: http://<IP>:3000  (first-run wizard; later UI often on 80)"
echo "  - Vaultwarden: http://<IP>:8000"
echo "  - FileBrowser: http://<IP>:8080  (default admin/admin — change immediately)"
