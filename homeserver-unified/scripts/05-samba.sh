#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
load_conf
ROOT="$(kit_root)"

getent group smbusers >/dev/null || groupadd --system smbusers
usermod -aG smbusers "$ADMIN_USER"
install -d -o root -g smbusers -m 2770 /srv/data/shared
install -d -o "$ADMIN_USER" -g "$ADMIN_USER" -m 0750 /srv/data/sync

install -m 0644 "$ROOT/config/smb.conf" /etc/samba/smb.conf
testparm -s /etc/samba/smb.conf >/dev/null
systemctl enable --now smbd
systemctl disable --now nmbd 2>/dev/null || true

printf '\nSet the SMB password for %s\n' "$ADMIN_USER"
smbpasswd -a "$ADMIN_USER"
smbpasswd -e "$ADMIN_USER"
LAN_IP="$(ip -4 -o addr show dev "$LAN_IF" | awk '{print $4}' | cut -d/ -f1 | head -n1)"
log "Samba share: \\\\${LAN_IP}\\shared"
