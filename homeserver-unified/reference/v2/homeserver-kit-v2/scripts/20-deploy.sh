#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need_root
need_cmd docker
cd /opt/homeserver
[[ -f .env && -f compose.yaml ]] || die 'compose.yaml یا .env در /opt/homeserver نیست.'
mountpoint -q /srv || die '/srv mount نشده است.'
docker compose config -q
install -d -m 0750 /srv/appdata/{syncthing,uptime-kuma,portainer} /srv/data/{shared,sync}
docker compose pull
docker compose up -d --remove-orphans
log 'Compose مستقر شد. UIها را فقط از شبکه مجاز باز کنید و رمزهای اولیه قوی بسازید.'
