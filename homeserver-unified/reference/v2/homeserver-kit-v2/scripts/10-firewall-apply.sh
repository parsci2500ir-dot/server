#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need_root
need_cmd nft
CONF=/etc/homeserver/firewall.env
[[ -r $CONF ]] || die "فایل تنظیمات نیست: $CONF"
# shellcheck disable=SC1090
source "$CONF"
: "${LAN_IFACE:?LAN_IFACE را تنظیم کنید}" "${LAN4:?LAN4 را تنظیم کنید}" "${TAILSCALE_IFACE:=tailscale0}" "${ALLOW_PORTAINER_LAN:=0}" "${TAILSCALE_UDP_PORT:=41641}"
[[ $LAN_IFACE =~ ^[A-Za-z0-9_.:-]+$ && $TAILSCALE_IFACE =~ ^[A-Za-z0-9_.:-]+$ ]] || die 'نام رابط نامعتبر است.'
[[ $LAN4 == *"/"* ]] || die 'LAN4 باید CIDR باشد.'
[[ $ALLOW_PORTAINER_LAN == 0 || $ALLOW_PORTAINER_LAN == 1 ]] || die 'ALLOW_PORTAINER_LAN باید 0 یا 1 باشد.'
[[ $TAILSCALE_UDP_PORT =~ ^[0-9]+$ ]] && ((TAILSCALE_UDP_PORT >= 1 && TAILSCALE_UDP_PORT <= 65535)) || die 'TAILSCALE_UDP_PORT نامعتبر است.'
# Ensure interface exists to reduce accidental lockout.
[[ -d "/sys/class/net/$LAN_IFACE" ]] || die "رابط LAN پیدا نشد: $LAN_IFACE"
TCP_LAN_PORTS='22, 445, 3001, 8384, 22000'
[[ $ALLOW_PORTAINER_LAN == 1 ]] && TCP_LAN_PORTS='22, 445, 3001, 8384, 9443, 22000'
NFT=/run/homeserver.nft
{
cat <<NFT
 destroy table inet homeserver
 table inet homeserver {
   set lan4 { type ipv4_addr; flags interval; elements = { $LAN4 } }
NFT
if [[ -n ${LAN6:-} ]]; then
  [[ $LAN6 == *"/"* ]] || die 'LAN6 باید CIDR باشد یا خالی بماند.'
  printf '   set lan6 { type ipv6_addr; flags interval; elements = { %s } }\n' "$LAN6"
fi
cat <<NFT
   chain input {
     type filter hook input priority -10; policy drop;
     iifname "lo" accept
     ct state established,related accept
     ct state invalid drop
     meta l4proto { icmp, ipv6-icmp } accept
     udp dport $TAILSCALE_UDP_PORT accept
     iifname "$LAN_IFACE" udp sport 67 udp dport 68 accept
     iifname "$LAN_IFACE" udp sport 547 udp dport 546 accept
     iifname "$LAN_IFACE" ip saddr @lan4 tcp dport { $TCP_LAN_PORTS } accept
     iifname "$LAN_IFACE" ip saddr @lan4 udp dport { 21027, 22000 } accept
NFT
if [[ -n ${LAN6:-} ]]; then
  cat <<NFT
     iifname "$LAN_IFACE" ip6 saddr @lan6 tcp dport { $TCP_LAN_PORTS } accept
     iifname "$LAN_IFACE" ip6 saddr @lan6 udp dport { 21027, 22000 } accept
NFT
fi
cat <<NFT
     iifname "$TAILSCALE_IFACE" tcp dport { 22, 445, 3001, 8384, 9443, 22000 } accept
     iifname "$TAILSCALE_IFACE" udp dport { 22000 } accept
   }
   chain output { type filter hook output priority -10; policy accept; }
 }
NFT
} > "$NFT"
nft -c -f "$NFT" || die 'اعتبارسنجی nft ناموفق؛ جدول فعلی بدون تغییر باقی ماند.'
# Install a stable copy for boot-time re-application; do not self-copy when systemd runs it.
if [[ $(readlink -f "$0") != /usr/local/lib/homeserver/firewall-apply.sh ]]; then
  install -d -m 0750 /usr/local/lib/homeserver
  install -m 0750 "$(dirname "$0")/10-firewall-apply.sh" /usr/local/lib/homeserver/firewall-apply.sh
  install -m 0640 "$(dirname "$0")/lib.sh" /usr/local/lib/homeserver/lib.sh
  install -m 0644 "$(dirname "$0")/../systemd/homeserver-firewall.service" /etc/systemd/system/homeserver-firewall.service
  systemctl daemon-reload
  systemctl enable homeserver-firewall.service >/dev/null
fi
nft -f "$NFT" || die 'اعمال nft ناموفق؛ تراکنش nft باید تغییر را اتمیک لغو کرده باشد.'
install -m 0640 "$NFT" /etc/homeserver/nftables.last
log 'جدول اختصاصی inet homeserver اعمال و برای بوت فعال شد. SSH را از نشست دوم آزمایش کنید.'
