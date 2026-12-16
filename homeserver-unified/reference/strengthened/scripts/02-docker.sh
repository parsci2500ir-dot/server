#!/usr/bin/env bash
set -euo pipefail
if [[ ${EUID} -ne 0 ]]; then echo "Run as root." >&2; exit 1; fi

. /etc/os-release
if [[ "$ID" != "debian" || "$VERSION_CODENAME" != "trixie" ]]; then
  echo "This script expects Debian 13 (trixie). Detected: $PRETTY_NAME" >&2
  exit 1
fi

if ! mountpoint -q /srv; then
  echo "WARNING: /srv is not a mount point. Docker data-root will be placed under /srv/docker."
  echo "It is strongly recommended to use a separate /srv partition."
  read -r -p "Continue anyway? [y/N]: " ans
  [[ "${ans,,}" == "y" ]] || exit 1
fi

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y ca-certificates curl
# Remove conflicting packages
DEBIAN_FRONTEND=noninteractive apt-get remove -y docker.io docker-compose docker-doc podman-docker containerd runc 2>/dev/null || true

install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

cat >/etc/apt/sources.list.d/docker.sources <<EOF2
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: ${VERSION_CODENAME}
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF2

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y \
  docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

install -m 0644 "$(dirname "$0")/../config/daemon.json" /etc/docker/daemon.json
install -d -m 0711 /srv/docker

systemctl daemon-reload
systemctl enable --now docker
systemctl restart docker

docker version
docker compose version
echo "Docker ready. data-root=/srv/docker"
