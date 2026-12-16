#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
need_cmd docker
dest="${1:-/srv/data/shared/homeserver-root.crt}"

docker container inspect caddy >/dev/null 2>&1 \
  || die "caddy container not found. Run scripts/06-deploy.sh first."

# Caddy issues its internal root a few seconds after first start; retry
# bounded instead of failing (00-install.sh runs this right after deploy).
ok=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if docker cp caddy:/data/caddy/pki/authorities/local/root.crt "$dest" 2>/dev/null; then
    ok=1
    break
  fi
  sleep 3
done
[[ "$ok" == 1 ]] || die "CA root not present after 30s. Check: docker compose logs caddy"
chmod 0644 "$dest"
log "CA written to $dest"
log "Install this root on each client or the browser will reject https://*.hs.lan"
