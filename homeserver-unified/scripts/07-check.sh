#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"

if [[ "${1:-}" == "--ready" ]]; then
  # Readiness: probe the real dependencies, each with a hard budget.
  # DNS first (every LAN connection starts with it), then the TLS edge,
  # then one service behind the edge. Bounded: three probes, fixed
  # timeouts, no credentials. Default mode below stays a cheap liveness
  # view and is unchanged.
  errors=0
  if grep -q . < <(dig +time=2 +tries=1 +short @127.0.0.1 home.hs.lan 2>/dev/null); then
    echo "OK   dns    home.hs.lan via AdGuard (127.0.0.1)"
  else
    echo "FAIL dns    home.hs.lan did not resolve via 127.0.0.1"
    errors=$((errors+1))
  fi
  for site in home files; do
    code="$(curl -sk --max-time 5 --resolve ${site}.hs.lan:443:127.0.0.1 \
      -o /dev/null -w '%{http_code}' https://${site}.hs.lan/ || true)"
    case "$code" in
      2*|3*|401) echo "OK   edge   https://${site}.hs.lan ($code)" ;;
      *) echo "FAIL edge   https://${site}.hs.lan ($code)"; errors=$((errors+1)) ;;
    esac
  done
  echo "readiness: $errors failed probe(s)"
  [[ "$errors" -eq 0 ]]
  exit $?
fi

echo '=== OS ==='
grep -E '^(PRETTY_NAME|VERSION_CODENAME)=' /etc/os-release || true
echo '=== mounts ==='
findmnt -T /srv || true
df -h / /srv || true
echo '=== memory ==='
free -h
swapon --show || true
echo '=== host services ==='
systemctl --no-pager --full is-active ssh smbd docker tailscaled homeserver-firewall homeserver-docker-user fail2ban homeserver-backup.timer homeserver-health.timer || true
echo '=== containers ==='
if [[ -f /opt/homeserver/compose.yaml ]] && command -v docker >/dev/null 2>&1; then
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
