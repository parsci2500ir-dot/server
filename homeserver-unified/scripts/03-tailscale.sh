#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y curl ca-certificates
if ! command -v tailscale >/dev/null 2>&1; then
  curl -fsSL https://tailscale.com/install.sh | sh
fi
systemctl enable --now tailscaled
cat <<'ENDMSG'
Tailscale is installed.

Run:
  tailscale up --hostname=homeserver --ssh=false --accept-dns=false

--accept-dns=false keeps AdGuard as the resolver.
Do not port-forward 22, 53, 80, 443, 445, or 8384.
ENDMSG
