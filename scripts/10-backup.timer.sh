#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
ROOT="$(kit_root)"
# The installed script cannot see the kit's lib.sh, so it falls back to
# /usr/local/lib/homeserver/lib.sh (pattern proven by the v2 kit). Without
# this, /usr/local/sbin/homeserver-backup died on its source line and the
# nightly timer failed every single run.
install -d -m 0750 /usr/local/lib/homeserver
install -m 0640 "$ROOT/scripts/lib.sh" /usr/local/lib/homeserver/lib.sh
install -m 0755 "$ROOT/scripts/08-backup.sh" /usr/local/sbin/homeserver-backup
cat > /etc/systemd/system/homeserver-backup.service <<'ENDUNIT'
[Unit]
Description=Home server restic backup
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/homeserver-backup
Nice=10
IOSchedulingClass=idle
# Without this the unit inherits DefaultTimeoutStartSec (90s on Debian) and
# systemd kills the restic job mid-run once data grows past what fits in 90s.
# On TimeoutStartSec/stop, restic removes its repository lock on SIGTERM.
TimeoutStartSec=6h
ENDUNIT
cat > /etc/systemd/system/homeserver-backup.timer <<'ENDUNIT'
[Unit]
Description=Daily home server backup

[Timer]
# 02:30, not 03:30: unattended-upgrades reboots at 04:15 (if a kernel
# update landed that day), which used to land in the middle of a running
# backup. Two hours of margin before the reboot window, and a Persistent
# timer catches up after the reboot if the machine was down.
OnCalendar=*-*-* 02:30:00
Persistent=true
RandomizedDelaySec=20m

[Install]
WantedBy=timers.target
ENDUNIT
systemctl daemon-reload
systemctl enable --now homeserver-backup.timer
systemctl list-timers homeserver-backup.timer --no-pager
log "Re-run this script after any change to 08-backup.sh; it refreshes both"
log "/usr/local/sbin/homeserver-backup and the systemd unit."
