#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need_root
need_cmd smbpasswd
mountpoint -q /srv || die '/srv mount جدا نیست.'
getent group sambashare >/dev/null || groupadd --system sambashare
read -r -p 'نام کاربر لینوکسی موجود برای Samba: ' SMB_USER
[[ -n $SMB_USER && $SMB_USER != root ]] || die 'کاربر نامعتبر است.'
getent passwd "$SMB_USER" >/dev/null || die 'ابتدا کاربر لینوکس را بسازید.'
usermod -aG sambashare "$SMB_USER"
chown root:sambashare /srv/data/shared
chmod 2770 /srv/data/shared
CONF=/etc/samba/smb.conf
BACKUP=''
if [[ -e $CONF ]]; then
  BACKUP="$CONF.backup.$(date +%Y%m%d%H%M%S)"
  cp -a "$CONF" "$BACKUP"
fi
install -m 0644 "$(dirname "$0")/../config/smb.conf" "$CONF"
if ! testparm -s >/dev/null; then
  if [[ -n $BACKUP ]]; then cp -a "$BACKUP" "$CONF"; else rm -f "$CONF"; fi
  die 'پیکربندی Samba نامعتبر است؛ فایل قبلی بازیابی شد.'
fi
smbpasswd -a "$SMB_USER"
smbpasswd -e "$SMB_USER"
systemctl enable --now smbd
systemctl restart smbd
log 'Samba فعال شد؛ دسترسی شبکه فقط با nftables و حساب smbpasswd محدود است.'
