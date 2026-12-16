#!/usr/bin/env bash
set -euo pipefail
if [[ ${EUID} -ne 0 ]]; then echo "Run as root." >&2; exit 1; fi

echo '=== OS ==='
cat /etc/os-release | grep -E '^(PRETTY_NAME|VERSION_CODENAME)='
echo '=== Disks ==='
lsblk -f
df -h / /srv
echo '=== Memory and swap ==='
free -h
swapon --show
echo '=== Services ==='
systemctl --no-pager --full status ssh smbd homeserver-firewall docker tailscaled 2>/dev/null || true
echo '=== Containers ==='
cd /opt/homeserver && docker compose ps
echo '=== Tailscale ==='
tailscale status || true
echo '=== Firewall ==='
nft list ruleset
