#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need_root
need_cmd sshd
read -r -p 'نام کاربر SSH عادی (غیر root): ' SSH_USER
[[ -n $SSH_USER && $SSH_USER != root ]] || die 'کاربر نامعتبر است.'
HOME_DIR=$(getent passwd "$SSH_USER" | cut -d: -f6)
[[ -n $HOME_DIR && -s "$HOME_DIR/.ssh/authorized_keys" ]] || die 'برای این کاربر authorized_keys معتبر پیدا نشد.'
printf '\nتأیید کنید که در یک نشست SSH جداگانه ورود با کلید را با موفقیت آزمایش کرده‌اید.\n'
read -r -p 'برای خاموش‌کردن PasswordAuthentication بنویسید I_TESTED_KEY_LOGIN: ' ACK
[[ $ACK == I_TESTED_KEY_LOGIN ]] || die 'تأیید نشد؛ تغییری انجام نشد.'
install -d -m 0755 /etc/ssh/sshd_config.d
CONF=/etc/ssh/sshd_config.d/00-homeserver-key-only.conf
BACKUP=''
if [[ -e $CONF ]]; then
  BACKUP="$CONF.backup.$(date +%Y%m%d%H%M%S)"
  cp -a "$CONF" "$BACKUP"
fi
rollback_config(){
  if [[ -n $BACKUP ]]; then cp -a "$BACKUP" "$CONF"; else rm -f "$CONF"; fi
}
cat > "$CONF" <<'CFG'
PermitRootLogin no
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
X11Forwarding no
MaxAuthTries 4
LoginGraceTime 30
CFG
if ! sshd -t; then
  rollback_config
  die 'sshd -t ناموفق بود؛ تنظیم قبلی برگردانده شد.'
fi
EFFECTIVE=$(sshd -T -C "user=$SSH_USER,host=localhost,addr=127.0.0.1")
if ! grep -qx 'passwordauthentication no' <<<"$EFFECTIVE" || ! grep -qx 'permitrootlogin no' <<<"$EFFECTIVE"; then
  rollback_config
  die 'تنظیم مؤثر امن نیست؛ فایل قبلی برگردانده شد. بررسی دستی لازم است.'
fi
systemctl reload ssh
log 'ورود رمز عبور SSH خاموش شد. نشست فعلی را نبندید تا ورود کلیدی دوباره تأیید شود.'
