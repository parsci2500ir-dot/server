#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"
require_root
load_conf

NFT="$(mktemp)"
cat > "$NFT" <<ENDNFT
table inet homeserver {
  chain input {
    type filter hook input priority filter; policy drop;

    iifname "lo" accept
    ct state established,related accept
    ct state invalid drop

    ip protocol icmp icmp type echo-request limit rate 5/second burst 10 packets accept
    ip protocol icmp accept
    meta l4proto ipv6-icmp limit rate 5/second burst 10 packets accept
    meta l4proto ipv6-icmp accept

    iifname "$LAN_IF" ip saddr $LAN_NET tcp dport { 22, 445, 8384, 22000 } accept
    iifname "$LAN_IF" ip saddr $LAN_NET udp dport { 21027, 22000, 41641 } accept

    iifname "tailscale0" ip saddr 100.64.0.0/10 tcp dport { 22, 445, 8384, 22000 } accept
    iifname "tailscale0" ip saddr 100.64.0.0/10 udp dport { 22000, 41641 } accept
    iifname "tailscale0" ip6 saddr fd7a:115c:a1e0::/48 tcp dport { 22, 445, 8384, 22000 } accept
    iifname "tailscale0" ip6 saddr fd7a:115c:a1e0::/48 udp dport 22000 accept
  }

  chain output {
    type filter hook output priority filter; policy accept;
  }
}
ENDNFT
nft -c -f "$NFT"
install -m 0644 "$NFT" /etc/homeserver/nftables.nft
rm -f "$NFT"

cat > /usr/local/sbin/homeserver-docker-user <<ENDDU
#!/bin/sh
set -eu
LAN_IF="$LAN_IF"
LAN_NET="$LAN_NET"
if iptables -nL DOCKER-USER >/dev/null 2>&1; then
  iptables -F DOCKER-USER
  iptables -A DOCKER-USER -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
  iptables -A DOCKER-USER -i lo -j RETURN
  iptables -A DOCKER-USER -i tailscale0 -j RETURN
  iptables -A DOCKER-USER -i "$LAN_IF" -s "$LAN_NET" -j RETURN
  iptables -A DOCKER-USER -j DROP
fi
if ip6tables -nL DOCKER-USER >/dev/null 2>&1; then
  ip6tables -F DOCKER-USER
  ip6tables -A DOCKER-USER -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
  ip6tables -A DOCKER-USER -i lo -j RETURN
  ip6tables -A DOCKER-USER -i tailscale0 -j RETURN
  ip6tables -A DOCKER-USER -j DROP
fi
ENDDU
chmod 0755 /usr/local/sbin/homeserver-docker-user

cat > /usr/local/sbin/homeserver-firewall-apply <<'ENDAPPLY'
#!/bin/sh
set -eu
nft delete table inet homeserver 2>/dev/null || true
nft -c -f /etc/homeserver/nftables.nft
nft -f /etc/homeserver/nftables.nft
if [ -x /usr/local/sbin/homeserver-docker-user ]; then
  /usr/local/sbin/homeserver-docker-user || true
fi
ENDAPPLY
chmod 0755 /usr/local/sbin/homeserver-firewall-apply

cat > /etc/systemd/system/homeserver-firewall.service <<'ENDUNIT'
[Unit]
Description=Home server firewall (nftables input + DOCKER-USER)
After=network-pre.target docker.service
Wants=network-pre.target
Before=network.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/homeserver-firewall-apply
ExecReload=/usr/local/sbin/homeserver-firewall-apply

[Install]
WantedBy=multi-user.target
ENDUNIT

systemctl daemon-reload
systemctl enable --now homeserver-firewall.service
systemctl restart homeserver-firewall.service
nft list table inet homeserver
log "Host input closed except SSH, SMB, and Syncthing from the LAN and Tailscale."
log "Container ports 80, 443, 53, and 8081 are limited by DOCKER-USER once Docker has created that chain."
