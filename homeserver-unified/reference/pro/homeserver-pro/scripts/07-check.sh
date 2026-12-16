#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
echo '=== OS ==='
grep -E '^(PRETTY_NAME|VERSION_CODENAME)=' /etc/os-release || true
echo '=== mounts ==='
findmnt -T /srv || true
df -h / /srv || true
echo '=== memory ==='
free -h
swapon --show || true
echo '=== host services ==='
systemctl --no-pager --full is-active ssh smbd docker tailscaled homeserver-firewall fail2ban homeserver-backup.timer || true
echo '=== containers ==='
if [[ -f /opt/homeserver/compose.yaml ]]; then
  docker compose -f /opt/homeserver/compose.yaml --project-directory /opt/homeserver ps
fi
echo '=== tailscale ==='
tailscale ip -4 2>/dev/null || true
echo '=== nft input table ==='
nft list table inet homeserver 2>/dev/null || echo 'missing'
echo '=== DOCKER-USER ==='
iptables -S DOCKER-USER 2>/dev/null || echo 'DOCKER-USER not created yet'
echo '=== listeners ==='
ss -tuln | grep -E ':(22|53|80|443|445|8081|8384|22000)([[:space:]]|$)' || true
