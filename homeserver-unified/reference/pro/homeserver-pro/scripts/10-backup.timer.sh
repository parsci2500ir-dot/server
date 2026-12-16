#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
ROOT="$(kit_root)"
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
ENDUNIT
cat > /etc/systemd/system/homeserver-backup.timer <<'ENDUNIT'
[Unit]
Description=Daily home server backup

[Timer]
OnCalendar=*-*-* 03:30:00
Persistent=true
RandomizedDelaySec=20m

[Install]
WantedBy=timers.target
ENDUNIT
systemctl daemon-reload
systemctl enable --now homeserver-backup.timer
systemctl list-timers homeserver-backup.timer --no-pager
