#!/usr/bin/env bash
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
echo "kit_root=$KIT"
echo "scripts=$(find "$KIT/scripts" -maxdepth 1 -type f -name "*.sh" | wc -l)"
# Count only keys directly under the top-level "services:" block; a plain
# grep on two-space keys also counts networks (edge, socket) and volumes
# (caddy_data, caddy_config) and reports 17 instead of 13.
echo "compose_services=$(awk '/^services:/{f=1;next} /^[a-z]/{f=0} f && /^  [a-z0-9_-]+:$/{c++} END{print c+0}' "$KIT/compose/compose.yaml")"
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
