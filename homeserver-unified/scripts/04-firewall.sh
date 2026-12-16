#!/usr/bin/env bash
set -euo pipefail
# shellcheck disable=SC1091
source "$(dirname "$0")/lib.sh"
require_root
load_conf
# The edge network gets an explicit subnet (${EDGE_SUBNET} in compose.yaml,
# fixed by 02-docker.sh at install time) so this rule can pin the exact
# source range instead of admitting all of RFC1918.
if [[ -z "${EDGE_SUBNET:-}" ]]; then
  die "EDGE_SUBNET is missing from /etc/homeserver.conf. Run scripts/02-docker.sh, then re-run 04-firewall.sh."
fi

NFT="$(mktemp)"
# destroy + recreate live in ONE file: nft -f applies the whole file as a
# single transaction, so a validation failure or crash never leaves the
# table deleted (host unfiltered). Requires nft >= 1.0.7 ("destroy" is a
# no-op when the table does not exist).
cat > "$NFT" <<ENDNFT
destroy table inet homeserver
table inet homeserver {
  chain input {
    type filter hook input priority filter; policy drop;

    iifname "lo" accept
    ct state established,related accept
    ct state invalid drop

    # DHCPv4/DHCPv6 CLIENT replies (this host is a DHCP client; README asks
    # for a reservation). At boot and lease renewal the replies are broadcast
    # and must not depend on conntrack matching the request half of the flow:
    # with policy drop, losing them means the host silently loses its IP.
    iifname "$LAN_IF" udp sport 67 udp dport 68 accept
    iifname "$LAN_IF" udp sport 547 udp dport 546 accept

    # ICMP: the limiter must actually be enforced. A blanket
    # "ip protocol icmp accept" after the limited rule accepts the
    # echo-request packets that exceeded the rate, making the limit dead.
    ip protocol icmp icmp type echo-request limit rate 5/second burst 10 packets accept
    ip protocol icmp icmp type { destination-unreachable, time-exceeded, parameter-problem, router-advertisement, router-solicitation } accept
    ip protocol icmp drop
    meta l4proto ipv6-icmp icmpv6 type echo-request limit rate 5/second burst 10 packets accept
    meta l4proto ipv6-icmp icmpv6 type { destination-unreachable, packet-too-big, time-exceeded, parameter-problem, nd-router-advert, nd-router-solicit, nd-neighbor-solicit, nd-neighbor-advert } accept
    meta l4proto ipv6-icmp drop

    iifname "$LAN_IF" ip saddr $LAN_NET tcp dport { 22, 445, 8384, 9090, 22000 } accept
    iifname "$LAN_IF" ip saddr $LAN_NET udp dport { 21027, 22000, 41641 } accept

    iifname "tailscale0" ip saddr 100.64.0.0/10 tcp dport { 22, 445, 8384, 9090, 22000 } accept
    iifname "tailscale0" ip saddr 100.64.0.0/10 udp dport { 22000, 41641 } accept
    iifname "tailscale0" ip6 saddr fd7a:115c:a1e0::/48 tcp dport { 22, 445, 8384, 9090, 22000 } accept
    iifname "tailscale0" ip6 saddr fd7a:115c:a1e0::/48 udp dport 22000 accept

    # Host services reached THROUGH the edge container: Caddy proxies
    # sync.hs.lan and cockpit.hs.lan to host.docker.internal:8384/9090,
    # which resolves to the docker bridge gateway, so these packets arrive
    # on br-<edge>, never on $LAN_IF. Pin the exact edge subnet (set in
    # compose.yaml via EDGE_SUBNET, fixed by 02-docker.sh) instead of
    # admitting all of RFC1918, and only the two proxied ports. The socket
    # network is internal (no host routing), so it needs no rule here.
    ip saddr $EDGE_SUBNET tcp dport { 8384, 9090 } accept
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
# Atomically replace only the DOCKER-USER chain. iptables-restore
# --noflush swaps the chain in one commit: no window where the chain is
# empty, and rules Docker or the admin added elsewhere survive. The old
# "iptables -F" + append sequence left published ports (80/443/53/8081)
# unfiltered for the duration of every run and destroyed foreign rules.
fail_closed() {
  echo "DOCKER-USER chain not found but the docker service is running;" >&2
  echo "published container ports are UNFILTERED. Fix manually:" >&2
  echo "  systemctl restart docker.service" >&2
  echo "  /usr/local/sbin/homeserver-docker-user" >&2
  exit 1
}
apply_v4() {
  if ! iptables -nL DOCKER-USER >/dev/null 2>&1; then
    if systemctl is-active --quiet docker.service 2>/dev/null; then
      fail_closed
    fi
    # Docker is not up yet (first boot before docker.service): the edge
    # filter will be installed by homeserver-docker-user.service, which
    # is ordered After=docker.service.
    echo "docker not running yet; DOCKER-USER will be set once it is up."
    return 0
  fi
  iptables-restore --noflush <<EOF
*filter
:DOCKER-USER - [0:0]
-A DOCKER-USER -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
-A DOCKER-USER -i lo -j RETURN
-A DOCKER-USER -i tailscale0 -j RETURN
-A DOCKER-USER -i $LAN_IF -s $LAN_NET -j RETURN
-A DOCKER-USER -j DROP
COMMIT
EOF
}
apply_v6() {
  # Deliberate v4-only LAN policy here: LAN IPv6 clients are not admitted to
  # published ports. DNS rewrites (hs.lan) hand out A records only, so LAN
  # clients use IPv4; Tailscale IPv6 is allowed via the rule below.
  if ! ip6tables -nL DOCKER-USER >/dev/null 2>&1; then
    if systemctl is-active --quiet docker.service 2>/dev/null; then
      fail_closed
    fi
    echo "docker not running yet; DOCKER-USER (v6) will be set once it is up."
    return 0
  fi
  ip6tables-restore --noflush <<EOF
*filter
:DOCKER-USER - [0:0]
-A DOCKER-USER -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
-A DOCKER-USER -i lo -j RETURN
-A DOCKER-USER -i tailscale0 -j RETURN
-A DOCKER-USER -j DROP
COMMIT
EOF
}
apply_v4
apply_v6
ENDDU
chmod 0755 /usr/local/sbin/homeserver-docker-user

cat > /usr/local/sbin/homeserver-firewall-apply <<'ENDAPPLY'
#!/bin/sh
set -eu
# The file contains "destroy table" + the full table definition, so nft -f
# replaces it in a single transaction. Validate the whole file first: a
# corrupt config fails here and the live table is left untouched instead
# of leaving the host with no firewall (the old delete-then-apply sequence
# deleted the table before validating, so a bad file meant no firewall).
nft -c -f /etc/homeserver/nftables.nft
nft -f /etc/homeserver/nftables.nft
if [ -x /usr/local/sbin/homeserver-docker-user ]; then
  /usr/local/sbin/homeserver-docker-user || true
fi
ENDAPPLY
chmod 0755 /usr/local/sbin/homeserver-firewall-apply

# Two units, one per dependency:
# 1. The input table must be up as EARLY as possible in boot, before the
#    network and before Docker. The old unit ran After=docker.service, so
#    every boot (and every 04:15 unattended reboot) opened a window with no
#    host input filter at all while docker was activating.
# 2. The DOCKER-USER chain only exists once dockerd has created it, so its
#    unit is ordered After=docker.service. The apply helper also calls it
#    and tolerates the chain being absent (first boot, docker not up yet).
cat > /etc/systemd/system/homeserver-firewall.service <<'ENDUNIT'
[Unit]
Description=Home server firewall (nftables input table)
DefaultDependencies=no
After=local-fs.target network-pre.target
Wants=network-pre.target
Before=network.target docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/homeserver-firewall-apply
ExecReload=/usr/local/sbin/homeserver-firewall-apply

[Install]
WantedBy=multi-user.target
ENDUNIT

cat > /etc/systemd/system/homeserver-docker-user.service <<'ENDUNIT'
[Unit]
Description=DOCKER-USER chain policy for published container ports
After=docker.service
Wants=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/homeserver-docker-user

[Install]
WantedBy=multi-user.target
ENDUNIT

systemctl daemon-reload
systemctl enable --now homeserver-firewall.service
systemctl restart homeserver-firewall.service
systemctl enable --now homeserver-docker-user.service || log "DOCKER-USER unit starts after docker.service; run scripts/02-docker.sh first."
nft list table inet homeserver
log "Host input closed except SSH, SMB, and Syncthing from the LAN and Tailscale."
log "Container ports 80, 443, 53, and 8081 are limited by DOCKER-USER once Docker has created that chain."
