#!/usr/bin/env bash
# Turn off SSH password login, but only after key login has actually been
# tested. Ports the confirmed pattern from the v2 kit: an explicit
# acknowledgment phrase, a backup + rollback, and a check of the EFFECTIVE
# sshd config (not just sshd -t) before reload.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
need_cmd sshd

read -r -p "Linux username that will log in with a key: " SSH_USER
[[ -n "$SSH_USER" && "$SSH_USER" != root ]] || die "Invalid user."
HOME_DIR="$(getent passwd "$SSH_USER" | cut -d: -f6)"
[[ -n "$HOME_DIR" && -s "$HOME_DIR/.ssh/authorized_keys" ]] || die "No valid authorized_keys for $SSH_USER."

printf '\nFirst open a second SSH session and confirm key login actually works.\n'
read -r -p "Type I_TESTED_KEY_LOGIN to disable password authentication: " ACK
[[ "$ACK" == "I_TESTED_KEY_LOGIN" ]] || die "Not confirmed; nothing was changed."

# 00- prefix sorts before 20-homeserver.conf; sshd_config.d uses the first
# obtained value for each parameter, so this file wins.
CONF=/etc/ssh/sshd_config.d/00-homeserver-key-only.conf
BACKUP=""
if [[ -e "$CONF" ]]; then
  BACKUP="$CONF.backup.$(date +%Y%m%d%H%M%S)"
  cp -a "$CONF" "$BACKUP"
fi

rollback() {
  if [[ -n "$BACKUP" ]]; then cp -a "$BACKUP" "$CONF"; else rm -f "$CONF"; fi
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
  rollback
  die "sshd -t failed; previous config restored."
fi
EFFECTIVE="$(sshd -T -C "user=$SSH_USER,host=localhost,addr=127.0.0.1")"
if ! grep -qx 'passwordauthentication no' <<<"$EFFECTIVE" || ! grep -qx 'permitrootlogin no' <<<"$EFFECTIVE"; then
  rollback
  die "Effective sshd config is not key-only; previous file restored. Check manually."
fi
systemctl reload ssh
log "Password SSH login is off. Keep this session open and verify key login again."
