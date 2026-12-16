#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
ROOT="$(kit_root)"

DEFAULT_ADMIN="${SUDO_USER:-}"
ADMIN_USER="$(ask "Linux admin username" "$DEFAULT_ADMIN")"
id "$ADMIN_USER" >/dev/null 2>&1 || die "User $ADMIN_USER does not exist. Create it in the Debian installer."

CURRENT_TZ="$(timedatectl show -p Timezone --value 2>/dev/null || true)"
TZ_VALUE="$(ask "Timezone" "${CURRENT_TZ:-UTC}")"
# grep -q must not sit in a pipeline here: under pipefail it closes the pipe
# early on a match, timedatectl dies with SIGPIPE (141) and a VALID timezone
# gets rejected. A process substitution isolates the writer's exit status.
grep -qx -- "$TZ_VALUE" < <(timedatectl list-timezones 2>/dev/null) || die "Unknown timezone: $TZ_VALUE"

DEFAULT_IF="$(ip -4 route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')"
DEFAULT_NET=""
if [[ -n "$DEFAULT_IF" ]]; then
  DEFAULT_NET="$(ip -4 route show dev "$DEFAULT_IF" scope link 2>/dev/null | awk '$1 ~ /\// {print $1; exit}')"
fi
LAN_IF="$(ask "LAN interface" "${DEFAULT_IF:-enp3s0}")"
LAN_NET="$(ask "LAN subnet CIDR" "${DEFAULT_NET:-192.168.1.0/24}")"
ip link show "$LAN_IF" >/dev/null 2>&1 || die "Interface $LAN_IF not found."
[[ "$LAN_NET" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}/[0-9]{1,2}$ ]] || die "Invalid CIDR: $LAN_NET"

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get full-upgrade -y
apt-get install -y \
  sudo ca-certificates curl gnupg openssh-server nftables iptables \
  samba smartmontools unattended-upgrades rsync acl vim-tiny htop \
  lsof pciutils usbutils ethtool iproute2 iputils-ping dnsutils \
  chrony apparmor apparmor-utils fail2ban jq restic python3 python3-bcrypt cockpit cockpit-system cockpit-networkmanager cockpit-storaged

install -d -m 0755 /etc/homeserver /opt/homeserver \
  /srv/appdata /srv/data/shared /srv/data/sync /srv/docker /srv/backups
chmod 0711 /srv/docker
chmod 0750 /srv/backups

umask 077
# Preserve operator knobs (backup, deploy timeouts, etc.) across re-runs.
# Only the five required keys are rewritten; everything else is copied through.
OPTIONAL_LINES=""
if [[ -r /etc/homeserver.conf ]]; then
  OPTIONAL_LINES="$(grep -E '^(HOMESERVER_|AG_|RESTIC_|SMOKE_|EDGE_)' /etc/homeserver.conf || true)"
fi
{
  cat <<ENDCONF
ADMIN_USER=${ADMIN_USER}
TZ=${TZ_VALUE}
LAN_IF=${LAN_IF}
LAN_NET=${LAN_NET}
BASE_DOMAIN=hs.lan
ENDCONF
  if [[ -n "$OPTIONAL_LINES" ]]; then
    printf '\n# preserved optional knobs\n%s\n' "$OPTIONAL_LINES"
  fi
} > /etc/homeserver.conf
chmod 0600 /etc/homeserver.conf
umask 022

usermod -aG sudo "$ADMIN_USER"

install -d -m 0755 /etc/ssh/sshd_config.d
install -m 0644 "$ROOT/config/sshd-hardening.conf" /etc/ssh/sshd_config.d/20-homeserver.conf
sshd -t
systemctl enable --now ssh
systemctl reload ssh || systemctl restart ssh

install -m 0644 "$ROOT/config/sysctl-hardening.conf" /etc/sysctl.d/90-homeserver.conf
sysctl --system >/dev/null

install -d -m 0755 /etc/systemd/journald.conf.d
install -m 0644 "$ROOT/config/journald.conf" /etc/systemd/journald.conf.d/10-homeserver.conf
systemctl restart systemd-journald

install -m 0644 "$ROOT/config/50unattended-upgrades" /etc/apt/apt.conf.d/50unattended-upgrades
install -m 0644 "$ROOT/config/20auto-upgrades" /etc/apt/apt.conf.d/20auto-upgrades

timedatectl set-timezone "$TZ_VALUE"
systemctl enable --now chrony || systemctl enable --now chronyd
systemctl enable --now fstrim.timer || true

SMART_UNIT="$(systemctl list-unit-files --type=service --no-legend | awk '{print $1}' | grep -E '^smart(montools|d)\.service$' | head -n1 || true)"
if [[ -n "$SMART_UNIT" ]]; then
  systemctl enable --now "$SMART_UNIT"
fi

if ! grep -qx '/swapfile' < <(swapon --show=NAME --noheadings 2>/dev/null); then
  if [[ ! -e /swapfile ]]; then
    fallocate -l 4G /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=4096 status=progress
    chmod 0600 /swapfile
    mkswap /swapfile
  fi
  swapon /swapfile
fi
grep -qE '^/swapfile[[:space:]]' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
printf 'vm.swappiness = 10\nvm.vfs_cache_pressure = 50\n' > /etc/sysctl.d/91-homeserver-vm.conf
sysctl --system >/dev/null

install -d -m 0755 /etc/systemd/system/docker.service.d
cat > /etc/systemd/system/docker.service.d/10-require-srv.conf <<'ENDUNIT'
[Unit]
RequiresMountsFor=/srv/docker
ENDUNIT

install -d -m 0755 /etc/fail2ban/jail.d
install -m 0644 "$ROOT/config/fail2ban-homeserver.conf" /etc/fail2ban/jail.d/homeserver.conf
systemctl enable --now fail2ban
systemctl enable --now cockpit.socket || log "cockpit.socket not available on this image"

if systemctl is-active --quiet systemd-resolved 2>/dev/null; then
  install -d -m 0755 /etc/systemd/resolved.conf.d
  printf '[Resolve]\nDNSStubListener=no\n' > /etc/systemd/resolved.conf.d/no-stub.conf
  systemctl restart systemd-resolved
  ln -sf /run/systemd/resolve/resolv.conf /etc/resolv.conf
fi

log "Base ready. Admin=$ADMIN_USER TZ=$TZ_VALUE LAN=$LAN_IF $LAN_NET"
log "Confirm /srv is its own mount before installing Docker."
log "SSH password login stays enabled until you have tested a key."
