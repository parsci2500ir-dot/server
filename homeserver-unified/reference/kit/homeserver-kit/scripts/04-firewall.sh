#!/usr/bin/env bash
set -euo pipefail
if [[ ${EUID} -ne 0 ]]; then echo "Run as root." >&2; exit 1; fi

DEFAULT_IF="$(ip -4 route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')"
DEFAULT_NET=""
if [[ -n "$DEFAULT_IF" ]]; then
  DEFAULT_NET="$(ip -4 route show dev "$DEFAULT_IF" scope link 2>/dev/null | awk '$1 ~ /\// {print $1; exit}')"
fi

echo "Detected default interface: ${DEFAULT_IF:-not found}"
echo "Detected connected IPv4 subnet: ${DEFAULT_NET:-not found}"
echo "Current IPv4 routes:"
ip -4 route || true
read -r -p "LAN Ethernet interface [${DEFAULT_IF:-enp3s0}]: " LAN_IF
LAN_IF="${LAN_IF:-${DEFAULT_IF:-enp3s0}}"
read -r -p "LAN subnet in CIDR form [${DEFAULT_NET:-192.168.1.0/24}]: " LAN_NET
LAN_NET="${LAN_NET:-${DEFAULT_NET:-192.168.1.0/24}}"

if ! ip link show "$LAN_IF" >/dev/null 2>&1; then echo "Interface $LAN_IF not found." >&2; exit 1; fi
if [[ ! "$LAN_NET" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}/[0-9]{1,2}$ ]]; then
  echo "Invalid CIDR syntax: $LAN_NET" >&2; exit 1
fi

TMP="$(mktemp)"
cat >"$TMP" <<EOF2
define LAN_IF = "$LAN_IF"
define LAN_NET = $LAN_NET

table inet homeserver {
  chain input {
    type filter hook input priority 0; policy drop;

    iifname "lo" accept
    ct state invalid drop
    ct state established,related accept
    ip protocol icmp accept
    meta l4proto ipv6-icmp accept

    # LAN: admin SSH, SMB, app UIs, and Syncthing transport.
    iifname \$LAN_IF ip saddr \$LAN_NET tcp dport { 22, 445, 3001, 8384, 9443, 22000 } accept
    iifname \$LAN_IF ip saddr \$LAN_NET udp dport { 21027, 22000 } accept
    # Optional Tailscale direct peer-to-peer UDP listener on the LAN interface.
    iifname \$LAN_IF udp dport 41641 accept

    # Tailnet IPv4: private remote administration and file/sync access.
    iifname "tailscale0" ip saddr 100.64.0.0/10 tcp dport { 22, 445, 3001, 8384, 9443, 22000 } accept
    iifname "tailscale0" ip saddr 100.64.0.0/10 udp dport 22000 accept
  }

  chain output {
    type filter hook output priority 0; policy accept;
  }
}
EOF2

# Validate and apply only our own table. Never flush the entire ruleset:
# Tailscale and Docker may have their own netfilter tables/chains.
nft -c -f "$TMP"
install -d -m 0755 /etc/homeserver
install -m 0644 "$TMP" /etc/homeserver/nftables.conf
rm -f "$TMP"

cat >/usr/local/sbin/homeserver-firewall-apply <<'EOF2'
#!/bin/sh
set -eu
/usr/sbin/nft delete table inet homeserver 2>/dev/null || true
/usr/sbin/nft -c -f /etc/homeserver/nftables.conf
/usr/sbin/nft -f /etc/homeserver/nftables.conf
EOF2
chmod 0755 /usr/local/sbin/homeserver-firewall-apply

cat >/etc/systemd/system/homeserver-firewall.service <<'EOF2'
[Unit]
Description=Home Server host firewall (nftables)
DefaultDependencies=no
After=network-pre.target
Before=network.target
Wants=network-pre.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/homeserver-firewall-apply
ExecReload=/usr/local/sbin/homeserver-firewall-apply

[Install]
WantedBy=multi-user.target
EOF2

systemctl daemon-reload
systemctl enable --now homeserver-firewall.service
systemctl reload homeserver-firewall.service
nft list table inet homeserver

cat <<'EOF2'
Firewall enabled.
If you lose connectivity, use the local console and inspect /etc/homeserver/nftables.conf.
No router port-forwarding is required. Tailscale can fall back to DERP relays if direct NAT traversal fails.
EOF2
