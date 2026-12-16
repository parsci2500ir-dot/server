#!/usr/bin/env bash
set -euo pipefail
SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
LIB=""
for cand in "$SELF_DIR/lib.sh" /usr/local/lib/homeserver/lib.sh; do
  [[ -r "$cand" ]] && LIB="$cand" && break
done
[[ -n "$LIB" ]] || { echo "lib.sh missing" >&2; exit 1; }
# shellcheck disable=SC1090
source "$LIB"
require_root

CHECK="$SELF_DIR/07-check.sh"
[[ -x "$CHECK" ]] || CHECK=/usr/local/lib/homeserver/07-check.sh

install -d -m 0750 /var/log/homeserver
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="/var/log/homeserver/health-$STAMP.txt"
{
  echo "homeserver health report $STAMP"
  echo
  bash "$CHECK" 2>&1 || true
  echo
  bash "$CHECK" --ready 2>&1 || true
  echo
  df -h / /srv 2>/dev/null || true
  echo
  docker system df 2>/dev/null || true
} > "$OUT"
chmod 0640 "$OUT"
ls -1t /var/log/homeserver/health-*.txt 2>/dev/null | tail -n +31 | xargs -r rm -f
log "Health report: $OUT"
