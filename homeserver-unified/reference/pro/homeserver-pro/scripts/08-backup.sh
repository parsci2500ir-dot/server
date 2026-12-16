#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
command -v restic >/dev/null || die "restic is not installed."

install -d -m 0750 /srv/backups
REPO="${RESTIC_REPOSITORY:-/srv/backups/restic}"
PASSFILE=/etc/homeserver/restic-password
if [[ ! -f "$PASSFILE" ]]; then
  umask 077
  openssl rand -base64 36 > "$PASSFILE"
  chmod 0600 "$PASSFILE"
  log "Created $PASSFILE. Copy it off this disk or the snapshots are useless."
fi
export RESTIC_REPOSITORY="$REPO"
export RESTIC_PASSWORD_FILE="$PASSFILE"
case "$REPO" in
  sftp:*|rest:*|rclone:*|s3:*) ;;
  *)
    if [[ ! -d "$REPO/data" ]]; then
      restic init
    fi
    ;;
esac
restic backup \
  /srv/appdata \
  /opt/homeserver \
  /etc/homeserver \
  /etc/samba/smb.conf \
  /etc/ssh/sshd_config.d \
  --exclude /srv/appdata/adguard/work \
  --tag homeserver
restic forget --keep-daily 7 --keep-weekly 4 --prune
restic snapshots --tag homeserver
log "Same-disk snapshots are not a backup. Point RESTIC_REPOSITORY at another disk or host."
