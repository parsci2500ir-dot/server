#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need_root
[[ -r /etc/os-release ]] || die 'OS نامشخص است.'
. /etc/os-release
[[ ${ID:-} == debian && ${VERSION_ID:-} == 13 ]] || die 'این نسخه فقط برای Debian 13 تست/طراحی شده است.'
mountpoint -q /srv || die '/srv mount جداگانه نیست؛ نصب را متوقف کردم.'
need_cmd apt-get
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl nftables restic rsync samba jq util-linux openssh-server
install -d -m 0750 /etc/homeserver /srv/docker /srv/appdata/{syncthing,uptime-kuma,portainer} /srv/data/{shared,sync}
install -d -m 0750 /opt/homeserver
[[ -f /opt/homeserver/.env ]] || die 'ابتدا .env.example را به /opt/homeserver/.env کپی و ویرایش کنید.'
PUID=$(awk -F= '$1=="PUID"{print $2}' /opt/homeserver/.env | tail -n1)
PGID=$(awk -F= '$1=="PGID"{print $2}' /opt/homeserver/.env | tail -n1)
[[ $PUID =~ ^[0-9]+$ && $PGID =~ ^[0-9]+$ ]] || die 'PUID/PGID باید عدد معتبر در .env باشند.'
chown -R "$PUID:$PGID" /srv/data/sync /srv/appdata/syncthing /srv/appdata/uptime-kuma
log 'آماده‌سازی پایه تمام شد. Docker/Tailscale باید جداگانه نصب و پیکربندی شوند.'
