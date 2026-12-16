#!/usr/bin/env bash
# Shared helpers. Source this file; do not execute it.
set -euo pipefail

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
log() { printf '==> %s\n' "$*"; }

require_root() {
  [[ ${EUID} -eq 0 ]] || die "Run as root."
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Missing command: $1"
}

kit_root() {
  local caller
  caller="$(cd "$(dirname "${BASH_SOURCE[1]}")" && pwd)"
  cd "$caller/.." && pwd
}

load_conf() {
  [[ -f /etc/homeserver.conf ]] || die "Missing /etc/homeserver.conf. Run scripts/01-base.sh first."
  # shellcheck disable=SC1091
  . /etc/homeserver.conf
  [[ -n "${ADMIN_USER:-}" && -n "${TZ:-}" && -n "${LAN_IF:-}" && -n "${LAN_NET:-}" ]] || die "Incomplete /etc/homeserver.conf"
}

ask() {
  local prompt="$1" default="${2:-}" reply
  if [[ -n "$default" ]]; then
    read -r -p "$prompt [$default]: " reply
    printf '%s' "${reply:-$default}"
  else
    read -r -p "$prompt: " reply
    [[ -n "$reply" ]] || die "A value is required."
    printf '%s' "$reply"
  fi
}
