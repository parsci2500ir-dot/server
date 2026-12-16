#!/usr/bin/env bash
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
  echo "Run as root: su - then bash scripts/01-base.sh" >&2
  exit 1
fi

DEFAULT_ADMIN="${SUDO_USER:-}"
read -r -p "Linux admin username [${DEFAULT_ADMIN:-required}]: " ADMIN_USER
ADMIN_USER="${ADMIN_USER:-$DEFAULT_ADMIN}"
if [[ -z "$ADMIN_USER" ]] || ! id "$ADMIN_USER" >/dev/null 2>&1; then
  echo "User does not exist. Create it in Debian installer, then rerun." >&2
  exit 1
fi

read -r -p "Timezone [Europe/Berlin]: " TZ_INPUT
TZ_INPUT="${TZ_INPUT:-Europe/Berlin}"
if ! timedatectl list-timezones | grep -qx "$TZ_INPUT"; then
  echo "Invalid timezone: $TZ_INPUT" >&2
  exit 1
fi

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get full-upgrade -y
DEBIAN_FRONTEND=noninteractive apt-get install -y \
  sudo ca-certificates curl gnupg openssh-server nftables samba \
  smartmontools unattended-upgrades rsync acl vim-tiny htop \
  lsof pciutils usbutils ethtool iproute2 iputils-ping dnsutils \
  chrony apparmor apparmor-utils fail2ban logrotate jq

install -d -m 0755 /etc/homeserver
cat > /etc/homeserver.conf <<EOF2
ADMIN_USER=${ADMIN_USER}
TZ=${TZ_INPUT}
EOF2
chmod 0600 /etc/homeserver.conf
usermod -aG sudo "$ADMIN_USER"

install -d -m 0755 /etc/ssh/sshd_config.d
install -m 0644 "$(dirname "$0")/../config/sshd-hardening.conf" /etc/ssh/sshd_config.d/20-homeserver.conf
sshd -t
systemctl enable --now ssh
systemctl reload ssh || systemctl restart ssh

install -m 0644 "$(dirname "$0")/../config/sysctl-hardening.conf" /etc/sysctl.d/90-homeserver.conf
sysctl --system >/dev/null

install -d -m 0755 /etc/systemd/journald.conf.d
install -m 0644 "$(dirname "$0")/../config/journald.conf" /etc/systemd/journald.conf.d/10-homeserver.conf
systemctl restart systemd-journald

# unattended-upgrades: security only, reboot at 04:00 if needed
install -m 0644 "$(dirname "$0")/../config/50unattended-upgrades" /etc/apt/apt.conf.d/50unattended-upgrades
install -m 0644 "$(dirname "$0")/../config/20auto-upgrades" /etc/apt/apt.conf.d/20auto-upgrades

timedatectl set-timezone "$TZ_INPUT"
systemctl enable --now fstrim.timer chrony

SMART_UNIT="$(systemctl list-unit-files --type=service --no-legend | awk '{print $1}' | grep -E '^smart(montools|d)\.service$' | head -n1 || true)"
if [[ -n "$SMART_UNIT" ]]; then
  systemctl enable --now "$SMART_UNIT"
fi

# 4 GiB swapfile (partition layout intentionally has no swap partition)
if ! swapon --show=NAME --noheadings | grep -qx '/swapfile'; then
  if [[ ! -e /swapfile ]]; then
    fallocate -l 4G /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=4096 status=progress
    chmod 0600 /swapfile
    mkswap /swapfile
  fi
  swapon /swapfile
fi
if ! grep -qE '^/swapfile[[:space:]]' /etc/fstab; then
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi
cat >/etc/sysctl.d/91-homeserver-vm.conf <<'EOF2'
vm.swappiness = 10
vm.vfs_cache_pressure = 50
EOF2
sysctl --system >/dev/null

install -d -m 0755 /opt/homeserver /srv/appdata /srv/data /srv/docker /srv/backups
chmod 0711 /srv/docker
chmod 0750 /srv/backups

# Docker must wait for /srv
install -d -m 0755 /etc/systemd/system/docker.service.d
cat >/etc/systemd/system/docker.service.d/10-require-srv.conf <<'EOF2'
[Unit]
RequiresMountsFor=/srv/docker
EOF2

# fail2ban basic jail for sshd
install -d -m 0755 /etc/fail2ban/jail.d
cat >/etc/fail2ban/jail.d/homeserver.conf <<'EOF2'
[sshd]
enabled = true
port = ssh
filter = sshd
logpath = /var/log/auth.log
maxretry = 4
bantime = 1h
findtime = 10m
EOF2
systemctl enable --now fail2ban

echo
echo "Base setup complete. Admin user: $ADMIN_USER  Timezone: $TZ_INPUT"
echo "Verify /etc/fstab and that /srv is a real separate mounted partition before installing Docker."
echo "SSH password authentication remains enabled temporarily; add an SSH key and disable it only after confirming key login."
