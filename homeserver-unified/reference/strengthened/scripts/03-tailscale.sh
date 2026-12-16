#!/usr/bin/env bash
set -euo pipefail
if [[ ${EUID} -ne 0 ]]; then echo "Run as root." >&2; exit 1; fi

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y curl ca-certificates

if command -v tailscale >/dev/null 2>&1; then
  echo "Tailscale already installed: $(tailscale version 2>/dev/null || true)"
else
  curl -fsSL https://tailscale.com/install.sh | sh
fi

systemctl enable --now tailscaled

cat <<'EOF2'
Tailscale installed / ensured.

Next:
  tailscale up --hostname=homeserver --accept-dns=false

  (accept-dns=false recommended if you will use AdGuard Home as LAN DNS)

Open the login URL, authenticate, then verify:
  tailscale status
  tailscale ip -4
  tailscale ip -6

Do NOT create router port-forwarding rules for management services
(22, 445, 3001, 8080, 8384, 9443, 80/443 for AdGuard, 8000 for Vaultwarden).
EOF2
