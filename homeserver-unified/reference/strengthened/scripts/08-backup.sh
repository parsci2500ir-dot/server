#!/usr/bin/env bash
# Lightweight local backup of appdata + important configs.
# Destination should ideally be a separate disk mounted under /srv/backups or external.
set -euo pipefail
if [[ ${EUID} -ne 0 ]]; then echo "Run as root." >&2; exit 1; fi

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
DEST="/srv/backups/homeserver-${STAMP}"
mkdir -p "$DEST"

echo "Backing up to $DEST ..."

# Appdata
tar -C /srv -czf "$DEST/appdata.tar.gz" \
  --exclude='appdata/adguardhome/work' \
  appdata 2>/dev/null || true

# Samba + homeserver configs
tar -C / -czf "$DEST/etc-homeserver.tar.gz" \
  etc/samba/smb.conf \
  etc/homeserver \
  etc/ssh/sshd_config.d \
  etc/sysctl.d/90-homeserver.conf \
  etc/sysctl.d/91-homeserver-vm.conf \
  etc/docker/daemon.json \
  opt/homeserver/compose.yaml \
  opt/homeserver/.env 2>/dev/null || true

# Optional: keep only last N backups
KEEP=7
cd /srv/backups
ls -1d homeserver-* 2>/dev/null | sort -r | tail -n +$((KEEP+1)) | xargs -r rm -rf

echo "Backup finished: $DEST"
ls -lh "$DEST"
