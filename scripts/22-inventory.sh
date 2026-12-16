#!/usr/bin/env bash
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
echo "kit_root=$KIT"
echo "scripts=$(find "$KIT/scripts" -maxdepth 1 -type f -name "*.sh" | wc -l)"
echo "compose_services=$(grep -cE "^  [a-z0-9-]+:$" "$KIT/compose/compose.yaml" || true)"
echo "panel_assets=$(find "$KIT/compose/panel" -type f 2>/dev/null | wc -l)"
if [[ -f /opt/homeserver/compose.yaml ]]; then
  echo "deployed=yes"
else
  echo "deployed=no"
fi
if [[ -f /etc/homeserver.conf ]]; then
  # shellcheck disable=SC1091
  . /etc/homeserver.conf
  echo "admin_user=${ADMIN_USER:-}"
  echo "lan_if=${LAN_IF:-}"
  echo "lan_net=${LAN_NET:-}"
  echo "tz=${TZ:-}"
fi
