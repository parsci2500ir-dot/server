#!/usr/bin/env bash
set -euo pipefail
if [[ ${EUID} -ne 0 ]]; then echo "Run as root." >&2; exit 1; fi
if [[ ! -f /etc/homeserver.conf ]]; then
  echo "Run scripts/01-base.sh first." >&2
  exit 1
fi
. /etc/homeserver.conf

getent group smbusers >/dev/null || groupadd --system smbusers
usermod -aG sudo,smbusers "$ADMIN_USER"

install -d -o root -g smbusers -m 2770 /srv/data/shared
install -d -o "$ADMIN_USER" -g "$ADMIN_USER" -m 0750 /srv/data/sync
install -d -o "$ADMIN_USER" -g "$ADMIN_USER" -m 0750 \
  /srv/appdata/syncthing \
  /srv/appdata/uptime-kuma \
  /srv/appdata/portainer \
  /srv/appdata/adguardhome/work \
  /srv/appdata/adguardhome/conf \
  /srv/appdata/vaultwarden \
  /srv/appdata/filebrowser

# empty settings for filebrowser if missing
if [[ ! -f /srv/appdata/filebrowser/settings.json ]]; then
  echo '{}' > /srv/appdata/filebrowser/settings.json
  chown "$ADMIN_USER:$ADMIN_USER" /srv/appdata/filebrowser/settings.json
fi
touch /srv/appdata/filebrowser/database.db
chown "$ADMIN_USER:$ADMIN_USER" /srv/appdata/filebrowser/database.db

install -m 0644 "$(dirname "$0")/../config/smb.conf" /etc/samba/smb.conf
testparm -s /etc/samba/smb.conf >/dev/null
systemctl enable --now smbd
systemctl disable --now nmbd 2>/dev/null || true

printf '\nSet the SMB password for Linux user: %s\n' "$ADMIN_USER"
smbpasswd -a "$ADMIN_USER"
smbpasswd -e "$ADMIN_USER"

LAN_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
cat <<EOF2
Samba ready.
Windows path: \\\\${LAN_IP}\\shared
Note: log out and back in for supplementary groups to take effect in interactive shells.
EOF2
