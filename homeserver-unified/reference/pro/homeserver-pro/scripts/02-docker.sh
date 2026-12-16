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
install -m 0644 "$ROOT/config/daemon.json" /etc/docker/daemon.json
systemctl daemon-reload
systemctl enable --now docker
systemctl restart docker
docker version
docker compose version
log "Docker data-root is /srv/docker."
