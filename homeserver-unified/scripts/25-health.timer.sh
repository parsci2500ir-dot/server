#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
ROOT="$(kit_root)"
install -d -m 0750 /usr/local/lib/homeserver
install -m 0640 "$ROOT/scripts/lib.sh" /usr/local/lib/homeserver/lib.sh
install -m 0755 "$ROOT/scripts/07-check.sh" /usr/local/lib/homeserver/07-check.sh
install -m 0755 "$ROOT/scripts/21-health-report.sh" /usr/local/sbin/homeserver-health-report

cat > /etc/systemd/system/homeserver-health.service <<'ENDUNIT'
[Unit]
Description=Home server daily health report
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/homeserver-health-report
Nice=10
TimeoutStartSec=5m
ENDUNIT

cat > /etc/systemd/system/homeserver-health.timer <<'ENDUNIT'
[Unit]
Description=Daily homeserver health report

[Timer]
OnCalendar=*-*-* 06:15:00
Persistent=true
RandomizedDelaySec=15m

[Install]
WantedBy=timers.target
ENDUNIT

systemctl daemon-reload
systemctl enable --now homeserver-health.timer
systemctl list-timers homeserver-health.timer --no-pager
log "Daily health report timer enabled."
