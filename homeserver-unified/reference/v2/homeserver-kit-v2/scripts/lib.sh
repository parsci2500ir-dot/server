#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
log(){ printf '[%s] %s\n' "$(date --iso-8601=seconds)" "$*"; }
die(){ log "ERROR: $*" >&2; exit 1; }
need_root(){ [[ ${EUID:-$(id -u)} -eq 0 ]] || die 'اجرا با root/sudo لازم است.'; }
need_cmd(){ command -v "$1" >/dev/null 2>&1 || die "فرمان موجود نیست: $1"; }
