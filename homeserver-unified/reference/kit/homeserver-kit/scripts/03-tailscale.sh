#!/usr/bin/env bash
set -euo pipefail
if [[ ${EUID} -ne 0 ]]; then echo "Run as root." >&2; exit 1; fi
apt-get update
apt-get install -y curl ca-certificates
curl -fsSL https://tailscale.com/install.sh | sh
systemctl enable --now tailscaled
cat <<'EOF2'
Tailscale installed.
Next run:
  tailscale up --hostname=homeserver
Open the login URL it prints, authenticate, then verify:
  tailscale status
  tailscale ip -4
Do not create router port-forwarding rules for the server's management services.
EOF2
