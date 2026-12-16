#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
ROOT="$(kit_root)"

. /etc/os-release
[[ "$ID" == "debian" && "$VERSION_CODENAME" == "trixie" ]] || die "Expected Debian 13 (trixie), found ${PRETTY_NAME:-unknown}."
mountpoint -q /srv || die "/srv is not a mount point. Fix the partition layout before installing Docker."

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl
apt-get remove -y docker.io docker-compose docker-doc podman-docker containerd runc 2>/dev/null || true

install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
cat > /etc/apt/sources.list.d/docker.sources <<ENDSRC
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: ${VERSION_CODENAME}
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
ENDSRC
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

install -d -m 0755 /etc/docker /srv/docker
# daemon.json comes from the kit (single source of truth). Its
# default-address-pools setting is load-bearing: 04-firewall.sh pins the
# edge bridge subnet in the input table so Caddy can reach
# host.docker.internal:8384/9090 (sync and cockpit proxies). With the
# default random pools the edge bridge address would change between hosts
# and the pinned rule would silently stop matching. 172.30.0.0/16 in /24s
# stays clear of the default 172.17-172.29 range.
install -m 0644 "$ROOT/config/daemon.json" /etc/docker/daemon.json
# Record the fixed edge subnet for the firewall script (idempotent; keeps
# operator knobs like 01-base.sh does).
EDGE_SUBNET=172.30.0.0/24
if grep -q '^EDGE_SUBNET=' /etc/homeserver.conf 2>/dev/null; then
  sed -i "s|^EDGE_SUBNET=.*|EDGE_SUBNET=${EDGE_SUBNET}|" /etc/homeserver.conf
else
  printf 'EDGE_SUBNET=%s\n' "$EDGE_SUBNET" >> /etc/homeserver.conf
fi
# Record the fixed edge subnet for the firewall script (idempotent; keeps
# operator knobs like 01-base.sh does).
EDGE_SUBNET=172.30.0.0/24
if grep -q '^EDGE_SUBNET=' /etc/homeserver.conf 2>/dev/null; then
  sed -i "s|^EDGE_SUBNET=.*|EDGE_SUBNET=${EDGE_SUBNET}|" /etc/homeserver.conf
else
  printf 'EDGE_SUBNET=%s\n' "$EDGE_SUBNET" >> /etc/homeserver.conf
fi
systemctl daemon-reload
systemctl enable --now docker
systemctl restart docker
docker version
docker compose version
log "Docker data-root is /srv/docker; user-defined networks use 172.30.0.0/16 pools (edge = 172.30.0.0/24)."
