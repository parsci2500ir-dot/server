#!/usr/bin/env bash
LIB="$(dirname "$0")/lib.sh"
[[ -r $LIB ]] || LIB=/usr/local/lib/homeserver/lib.sh
source "$LIB"
need_root
need_cmd restic
need_cmd docker
CONF=/etc/homeserver/backup.env
[[ -r $CONF ]] || die "فایل تنظیمات نیست: $CONF"
# shellcheck disable=SC1090
source "$CONF"
: "${BACKUP_MOUNT:?}" "${RESTIC_REPOSITORY:?}" "${RESTIC_PASSWORD_FILE:?}"
[[ $BACKUP_MOUNT == /* && $RESTIC_REPOSITORY == "$BACKUP_MOUNT"/* ]] || die 'مخزن Restic باید داخل mount بکاپ باشد.'
mountpoint -q "$BACKUP_MOUNT" || die "دیسک بکاپ mount نیست: $BACKUP_MOUNT"
[[ -s $RESTIC_PASSWORD_FILE ]] || die 'فایل رمز Restic وجود ندارد یا خالی است.'
export RESTIC_REPOSITORY RESTIC_PASSWORD_FILE
COMPOSE_DIR=${COMPOSE_DIR:-/opt/homeserver}
exec 9>/run/lock/homeserver-backup.lock
flock -n 9 || die 'بکاپ دیگری در حال اجراست.'
cd "$COMPOSE_DIR"
[[ -f compose.yaml ]] || die 'compose.yaml پیدا نشد.'
mapfile -t RUNNING_SERVICES < <(docker compose ps --services --filter status=running)
restart_services(){
  if ((${#RUNNING_SERVICES[@]})); then docker compose start "${RUNNING_SERVICES[@]}" >/dev/null 2>&1 || true; fi
}
trap restart_services EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
# Quiesce only services that were running; preserve an administrator's stopped state.
if ((${#RUNNING_SERVICES[@]})); then docker compose stop "${RUNNING_SERVICES[@]}"; fi
if ! restic snapshots >/dev/null 2>&1; then
  restic init
fi
SOURCES=(/srv/data /srv/appdata /opt/homeserver /etc/homeserver)
for optional in /etc/samba /etc/ssh/sshd_config.d /etc/fstab /etc/hostname /etc/hosts /etc/systemd/system /etc/docker /var/lib/samba /usr/local/lib/homeserver /etc/apt/sources.list.d; do
  [[ -e $optional ]] && SOURCES+=("$optional")
done
restic backup "${SOURCES[@]}" --tag homeserver
restic forget --tag homeserver --keep-daily 7 --keep-weekly 5 --keep-monthly 12 --prune
restic check --read-data-subset=5%
log 'بکاپ موفق شد؛ سرویس‌ها با trap دوباره start می‌شوند.'
