#!/usr/bin/env bash
set -euo pipefail
if [[ ${EUID} -ne 0 ]]; then echo "Run as root." >&2; exit 1; fi
if [[ ! -f /etc/homeserver.conf ]]; then echo "Run scripts/01-base.sh first." >&2; exit 1; fi
. /etc/homeserver.conf

getent group smbusers >/dev/null || groupadd --system smbusers
usermod -aG sudo,smbusers "$ADMIN_USER"
install -d -o root -g smbusers -m 2770 /srv/data/shared
install -d -o "$ADMIN_USER" -g "$ADMIN_USER" -m 0750 /srv/data/sync
install -d -o "$ADMIN_USER" -g "$ADMIN_USER" -m 0750 /srv/appdata/syncthing /srv/appdata/uptime-kuma /srv/appdata/portainer

install -m 0644 "$(dirname "$0")/../config/smb.conf" /etc/samba/smb.conf
testparm -s /etc/samba/smb.conf
systemctl enable --now smbd
systemctl disable --now nmbd 2>/dev/null || true

printf '\nSet the SMB password for Linux user: %s\n' "$ADMIN_USER"
smbpasswd -a "$ADMIN_USER"
smbpasswd -e "$ADMIN_USER"

cat <<EOF2
Samba ready.
Windows path: \\$(hostname -I | awk '{print $1}')\shared
Note: log out and back in to the Linux account for new supplementary groups to appear in an interactive shell.
EOF2
