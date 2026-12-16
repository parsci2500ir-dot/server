#!/usr/bin/env bash
# Master sequential installer. Run as root from the kit directory.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ${EUID} -ne 0 ]]; then
  echo "Run as root." >&2
  exit 1
fi

echo "=== 01 base ==="
bash scripts/01-base.sh
echo
echo "=== 02 docker ==="
bash scripts/02-docker.sh
echo
echo "=== 03 tailscale ==="
bash scripts/03-tailscale.sh
echo
echo ">>> Connect Tailscale now (tailscale up --hostname=homeserver --accept-dns=false)"
echo ">>> Press Enter after authentication is complete..."
read -r _
echo
echo "=== 04 firewall ==="
bash scripts/04-firewall.sh
echo
echo "=== 05 samba ==="
bash scripts/05-samba.sh
echo
echo "=== 06 deploy ==="
bash scripts/06-deploy.sh
echo
echo "=== 07 check ==="
bash scripts/07-check.sh
echo
echo "Installation sequence finished."
echo "Review README_FA.md for post-install steps (SSH keys, AdGuard wizard, change FileBrowser password, etc.)."
