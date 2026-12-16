#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need_root
printf '\n== OS / uptime ==\n'; cat /etc/os-release | grep -E '^(PRETTY_NAME|VERSION_ID)=' || true; uptime
printf '\n== storage ==\n'; findmnt /srv || true; df -h / /srv; lsblk -f
printf '\n== memory ==\n'; free -h; swapon --show
printf '\n== services ==\n'; systemctl --no-pager --full status docker tailscaled homeserver-firewall homeserver-backup.timer 2>/dev/null || true
printf '\n== containers ==\n'; docker compose -f /opt/homeserver/compose.yaml --env-file /opt/homeserver/.env ps 2>/dev/null || true
printf '\n== firewall ==\n'; nft list table inet homeserver 2>/dev/null || true
printf '\n== tailscale ==\n'; tailscale status 2>/dev/null || true
printf '\n== backup mount ==\n'; grep -E '^BACKUP_MOUNT=' /etc/homeserver/backup.env 2>/dev/null || true
