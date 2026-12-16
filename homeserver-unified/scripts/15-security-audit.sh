#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
need_cmd ss
need_cmd systemctl

echo "=== listening ports (selected) ==="
ss -tuln | grep -E ':(22|53|80|443|445|8081|8384|9090|22000)([[:space:]]|$)' || true

echo "=== firewall units ==="
systemctl is-active homeserver-firewall homeserver-docker-user 2>/dev/null || true
nft list table inet homeserver 2>/dev/null | head -n 40 || echo "nft table missing"
iptables -S DOCKER-USER 2>/dev/null || echo "DOCKER-USER missing"

echo "=== sshd effective (sample) ==="
sshd -T 2>/dev/null | grep -E '^(permitrootlogin|passwordauthentication|pubkeyauthentication|maxauthtries) ' || true

echo "=== fail2ban ==="
systemctl is-active fail2ban 2>/dev/null || true
fail2ban-client status 2>/dev/null || true

echo "=== docker socket exposure ==="
if docker inspect socket-proxy >/dev/null 2>&1; then
  echo "socket-proxy container: present"
  docker inspect portainer --format 'binds={{json .HostConfig.Binds}}' 2>/dev/null || true
else
  echo "WARNING: socket-proxy container not found"
fi

echo "=== unattended-upgrades ==="
systemctl is-enabled unattended-upgrades 2>/dev/null || true

echo "=== world-writable under /srv (first 20) ==="
find /srv -xdev -type f -perm -0002 2>/dev/null | head -n 20 || true

echo "=== secrets file mode ==="
ls -l /opt/homeserver/initial-secrets.txt /opt/homeserver/.env /etc/homeserver/restic-password 2>/dev/null || true

log "Security audit finished (read-only)."
