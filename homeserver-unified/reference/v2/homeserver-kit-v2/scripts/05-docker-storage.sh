#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need_root
need_cmd docker
need_cmd jq
need_cmd rsync
mountpoint -q /srv || die '/srv mount جدا نیست؛ Docker را به مسیر نامطمئن منتقل نمی‌کنم.'
install -d -m 0710 /srv/docker /etc/docker /etc/systemd/system/docker.service.d
OLDROOT=$(docker info --format '{{.DockerRootDir}}')
[[ -n $OLDROOT && $OLDROOT == /* ]] || die 'DockerRootDir معتبر نیست.'
CFG=/etc/docker/daemon.json
TMP=$(mktemp)
CONFIG_WRITTEN=0
DOCKER_STOPPED=0
BACKUP_CONFIG=''
cleanup(){
  status=$?
  rm -f "$TMP"
  if ((status != 0)); then
    if ((CONFIG_WRITTEN)); then
      if [[ -n $BACKUP_CONFIG ]]; then cp -a "$BACKUP_CONFIG" "$CFG"; else rm -f "$CFG"; fi
      systemctl daemon-reload || true
    fi
    if ((DOCKER_STOPPED)); then systemctl restart docker.service || systemctl start docker.service || true; fi
  fi
}
trap cleanup EXIT
if [[ -s $CFG ]]; then
  jq -e 'type == "object"' "$CFG" >/dev/null || die 'daemon.json موجود، JSON معتبر نیست.'
  BACKUP_CONFIG="$CFG.backup.$(date +%Y%m%d%H%M%S)"
  cp -a "$CFG" "$BACKUP_CONFIG"
  jq '. + {"data-root":"/srv/docker", "log-driver":"local", "log-opts":{"max-size":"10m","max-file":"3"}}' "$CFG" > "$TMP"
else
  jq -n '{"data-root":"/srv/docker", "log-driver":"local", "log-opts":{"max-size":"10m","max-file":"3"}}' > "$TMP"
fi
if [[ $OLDROOT != /srv/docker ]] && [[ -d $OLDROOT ]] && find "$OLDROOT" -mindepth 1 -print -quit | grep -q .; then
  if find /srv/docker -mindepth 1 -print -quit | grep -q .; then
    die '/srv/docker خالی نیست و Docker root فعلی هم داده دارد؛ انتقال خودکار متوقف شد.'
  fi
  systemctl stop docker.service
  DOCKER_STOPPED=1
  rsync -aHAX --numeric-ids "$OLDROOT"/ /srv/docker/
fi
install -m 0644 "$TMP" "$CFG"
CONFIG_WRITTEN=1
cat > /etc/systemd/system/docker.service.d/10-homeserver-storage.conf <<'UNIT'
[Unit]
RequiresMountsFor=/srv
UNIT
systemctl daemon-reload
systemctl restart docker.service
NEWROOT=$(docker info --format '{{.DockerRootDir}}')
[[ $NEWROOT == /srv/docker ]] || die "DockerRootDir مورد انتظار نیست: $NEWROOT"
DOCKER_STOPPED=0
log 'Docker data-root روی /srv/docker تنظیم شد؛ لاگ‌ها نیز محدود شدند.'
