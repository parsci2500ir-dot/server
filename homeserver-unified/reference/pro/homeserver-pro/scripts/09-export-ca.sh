#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
dest="${1:-/srv/data/shared/homeserver-root.crt}"
docker cp caddy:/data/caddy/pki/authorities/local/root.crt "$dest"
chmod 0644 "$dest"
log "CA written to $dest"
log "Install this root on each client or the browser will reject https://*.hs.lan"
