#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
cd "$(kit_root)"
bash scripts/01-base.sh
bash scripts/02-docker.sh
bash scripts/03-tailscale.sh
printf '\nAuthenticate Tailscale, then press Enter.\n'
read -r _
bash scripts/04-firewall.sh
bash scripts/05-samba.sh
bash scripts/06-deploy.sh
bash scripts/10-backup.timer.sh
bash scripts/25-health.timer.sh
bash scripts/09-export-ca.sh || true
bash scripts/07-check.sh
bash scripts/15-security-audit.sh || true
log "Done. Open https://panel.hs.lan after CA install. Read README.md."
