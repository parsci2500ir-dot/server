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
echo
read -r -p "LAN Ethernet interface [${DEFAULT_IF:-enp3s0}]: " LAN_IF
LAN_IF="${LAN_IF:-${DEFAULT_IF:-enp3s0}}"
read -r -p "LAN subnet in CIDR form [${DEFAULT_NET:-192.168.1.0/24}]: " LAN_NET
LAN_NET="${LAN_NET:-${DEFAULT_NET:-192.168.1.0/24}}"

if ! ip link show "$LAN_IF" >/dev/null 2>&1; then
  echo "Interface $LAN_IF not found." >&2
  exit 1
fi
if [[ ! "$LAN_NET" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}/[0-9]{1,2}$ ]]; then
  echo "Invalid CIDR syntax: $LAN_NET" >&2
  exit 1
fi

# Ports:
# 22 SSH, 445 SMB, 3001 Uptime Kuma, 8080 FileBrowser,
# 8384 Syncthing GUI, 9443 Portainer HTTPS,
# 22000 Syncthing transport, 21027 Syncthing discovery,
# 53 AdGuard DNS, 80/443 AdGuard UI + DoH, 3000 AdGuard (legacy),
# 8000 Vaultwarden, 41641 Tailscale WireGuard

TMP="$(mktemp)"
cat >"$TMP" <<EOF2
define LAN_IF = "$LAN_IF"
define LAN_NET = $LAN_NET

table inet homeserver {
  chain input {
    type filter hook input priority filter; policy drop;

    iifname "lo" accept
    ct state invalid drop
    ct state established,related accept

    # ICMP (rate-limited)
    ip protocol icmp icmp type echo-request limit rate 5/second accept
    ip protocol icmp accept
    meta l4proto ipv6-icmp limit rate 5/second accept
    meta l4proto ipv6-icmp accept

    # LAN IPv4
    iifname \$LAN_IF ip saddr \$LAN_NET tcp dport {
      22, 53, 80, 443, 445, 3000, 3001, 8000, 8080, 8384, 9443, 22000
    } accept
    iifname \$LAN_IF ip saddr \$LAN_NET udp dport {
      53, 21027, 22000, 41641
    } accept

    # Tailscale IPv4 (CGNAT)
    iifname "tailscale0" ip saddr 100.64.0.0/10 tcp dport {
      22, 53, 80, 443, 445, 3000, 3001, 8000, 8080, 8384, 9443, 22000
    } accept
    iifname "tailscale0" ip saddr 100.64.0.0/10 udp dport {
      53, 22000
    } accept

    # Tailscale IPv6 (ULA)
    iifname "tailscale0" ip6 saddr fd7a:115c:a1e0::/48 tcp dport {
      22, 53, 80, 443, 445, 3000, 3001, 8000, 8080, 8384, 9443, 22000
    } accept
    iifname "tailscale0" ip6 saddr fd7a:115c:a1e0::/48 udp dport {
      53, 22000
    } accept
  }

  chain forward {
    type filter hook forward priority filter; policy drop;
  }

  chain output {
    type filter hook output priority filter; policy accept;
  }
}
EOF2

# Validate only our table. Never flush the global ruleset.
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
Description=Home Server host firewall (nftables, isolated table)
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
systemctl reload homeserver-firewall.service || true
nft list table inet homeserver

cat <<'EOF2'
Firewall enabled (table inet homeserver only).

If you lose connectivity, use the local console and inspect:
  /etc/homeserver/nftables.conf
  nft list ruleset

No router port-forwarding is required. Tailscale falls back to DERP relays if needed.
EOF2
