#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
load_conf
ROOT="$(kit_root)"
mountpoint -q /srv || die "/srv is not a mount point."
command -v docker >/dev/null || die "Docker is missing. Run scripts/02-docker.sh."

if ss -lntu | awk '{print $5}' | grep -Eq '(^|:)53$'; then
  die "Port 53 is already in use. Free it before starting AdGuard."
fi

ADMIN_UID="$(id -u "$ADMIN_USER")"
ADMIN_GID="$(id -g "$ADMIN_USER")"
install -d -o "$ADMIN_UID" -g "$ADMIN_GID" -m 0750 \
  /srv/appdata/homepage /srv/appdata/portainer /srv/appdata/uptime-kuma \
  /srv/appdata/vaultwarden /srv/appdata/filebrowser /srv/appdata/beszel \
  /srv/appdata/syncthing /srv/appdata/adguard/conf /srv/appdata/adguard/work \
  /srv/data/sync

install -d -m 0755 /opt/homeserver/caddy
install -m 0644 "$ROOT/compose/compose.yaml" /opt/homeserver/compose.yaml
install -m 0644 "$ROOT/compose/caddy/Caddyfile" /opt/homeserver/caddy/Caddyfile
for f in settings.yaml services.yaml widgets.yaml docker.yaml; do
  if [[ ! -f /srv/appdata/homepage/$f ]]; then
    install -m 0644 "$ROOT/compose/homepage/$f" /srv/appdata/homepage/$f
  fi
done
chown -R "$ADMIN_UID:$ADMIN_GID" /srv/appdata/homepage

LAN_IP="$(ip -4 -o addr show dev "$LAN_IF" | awk '{print $4}' | cut -d/ -f1 | head -n1)"
[[ -n "$LAN_IP" ]] || die "No IPv4 address on $LAN_IF."

SECRETS=/opt/homeserver/initial-secrets.txt
FB_PASS=""
if [[ ! -f /opt/homeserver/.env ]]; then
  VW_TOKEN="$(openssl rand -base64 32 | tr -d '\n')"
  FB_PASS="$(openssl rand -base64 18 | tr -d '/+=' | head -c 20)"
  umask 077
  cat > /opt/homeserver/.env <<EOF
PUID=${ADMIN_UID}
PGID=${ADMIN_GID}
TZ=${TZ}
VAULTWARDEN_ADMIN_TOKEN=${VW_TOKEN}
BESZEL_KEY=
BESZEL_TOKEN=
EOF
  cat > "$SECRETS" <<EOF
LAN_IP=${LAN_IP}
vaultwarden admin token: ${VW_TOKEN}
filebrowser user admin password: ${FB_PASS}
EOF
  chmod 0600 /opt/homeserver/.env "$SECRETS"
else
  log "Keeping existing /opt/homeserver/.env"
  touch "$SECRETS"
  chmod 0600 "$SECRETS"
fi

if [[ -f /srv/appdata/adguard/conf/AdGuardHome.yaml ]]; then
  log "Keeping existing AdGuardHome.yaml"
  AG_PASS=""
else
AG_PASS="$(openssl rand -base64 18 | tr -d '/+=' | head -c 20)"
AG_HASH="$(AG_PASS="$AG_PASS" python3 -c 'import bcrypt,os; print(bcrypt.hashpw(os.environ["AG_PASS"].encode(), bcrypt.gensalt(rounds=10)).decode())')"

cat > /srv/appdata/adguard/conf/AdGuardHome.yaml <<EOF
http:
  address: 0.0.0.0:8081
  session_ttl: 720h
users:
  - name: admin
    password: ${AG_HASH}
dns:
  bind_hosts:
    - 0.0.0.0
  port: 53
  upstream_dns:
    - https://dns.quad9.net/dns-query
    - 1.1.1.1
  bootstrap_dns:
    - 9.9.9.10
    - 1.1.1.1
  protection_enabled: true
  filtering_enabled: true
  parental_enabled: false
  querylog_enabled: true
  querylog_interval: 24h
  statistics_interval: 24h
  upstream_mode: parallel
  cache_size: 4194304
  filters_update_interval: 24
filtering:
  rewrites:
    - domain: hs.lan
      answer: ${LAN_IP}
    - domain: '*.hs.lan'
      answer: ${LAN_IP}
filters: []
EOF
chmod 0640 /srv/appdata/adguard/conf/AdGuardHome.yaml
printf 'adguard admin password: %s\n' "$AG_PASS" >> "$SECRETS"
fi

cd /opt/homeserver
docker compose pull
docker compose up -d
if [[ -x /usr/local/sbin/homeserver-docker-user ]]; then
  /usr/local/sbin/homeserver-docker-user || true
fi

if [[ -n "$FB_PASS" ]]; then
  ok=0
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
    if docker exec filebrowser filebrowser users ls >/dev/null 2>&1; then
      ok=1
      break
    fi
    sleep 3
  done
  if [[ "$ok" == 1 ]]; then
    docker exec filebrowser filebrowser users update admin --password "$FB_PASS" \
      || log "FileBrowser CLI rejected the password update."
  else
    log "FileBrowser was not ready. If login is admin/admin, change it. Intended password is in $SECRETS"
  fi
fi

log "Stack is up. Secrets: $SECRETS"
log "Set DHCP DNS to ${LAN_IP}, then open https://home.hs.lan after installing the Caddy CA (scripts/09-export-ca.sh)."
