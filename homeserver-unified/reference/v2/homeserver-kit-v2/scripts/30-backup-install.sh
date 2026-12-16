#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need_root
CONF=/etc/homeserver/backup.env
[[ -r $CONF ]] || die "فایل تنظیمات نیست: $CONF"
# shellcheck disable=SC1090
source "$CONF"
: "${BACKUP_MOUNT:?}" "${RESTIC_REPOSITORY:?}" "${RESTIC_PASSWORD_FILE:?}"
mountpoint -q "$BACKUP_MOUNT" || die "mount بکاپ در دسترس نیست: $BACKUP_MOUNT"
install -d -m 0700 "$(dirname "$RESTIC_PASSWORD_FILE")"
[[ -s $RESTIC_PASSWORD_FILE ]] || die "ابتدا یک رمز تصادفی در $RESTIC_PASSWORD_FILE قرار دهید (chmod 0600)."
install -d -m 0750 /usr/local/lib/homeserver
install -m 0640 "$(dirname "$0")/lib.sh" /usr/local/lib/homeserver/lib.sh
install -m 0750 "$(dirname "$0")/backup.sh" /usr/local/sbin/homeserver-backup
install -m 0644 "$(dirname "$0")/../systemd/homeserver-backup.service" /etc/systemd/system/
install -m 0644 "$(dirname "$0")/../systemd/homeserver-backup.timer" /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now homeserver-backup.timer
log 'timer بکاپ فعال شد؛ اجرای دستی نخست را با systemctl start آزمایش کنید.'
