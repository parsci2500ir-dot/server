#!/usr/bin/env bash
set -euo pipefail
if [[ ${EUID} -ne 0 ]]; then echo "Run as root." >&2; exit 1; fi

echo '=== OS ==='
grep -E '^(PRETTY_NAME|VERSION_CODENAME)=' /etc/os-release
echo
echo '=== Disks ==='
lsblk -f
df -h / /srv 2>/dev/null || df -h /
echo
echo '=== Memory and swap ==='
free -h
swapon --show
echo
echo '=== Services ==='
systemctl --no-pager --full status ssh smbd homeserver-firewall docker tailscaled fail2ban 2>/dev/null || true
echo
echo '=== Containers ==='
if [[ -d /opt/homeserver ]]; then
  cd /opt/homeserver && docker compose ps
else
  echo " /opt/homeserver not found"
fi
echo
echo '=== Tailscale ==='
tailscale status 2>/dev/null || echo "Tailscale not running"
echo
echo '=== Firewall (homeserver table) ==='
nft list table inet homeserver 2>/dev/null || echo "homeserver table not present"
echo
echo '=== Listening ports (sample) ==='
ss -tuln | grep -E ':(22|53|80|443|445|3000|3001|8000|8080|8384|9443|22000)\s' || true
