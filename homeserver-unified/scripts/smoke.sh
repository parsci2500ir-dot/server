#!/usr/bin/env bash
# Smoke and load check for the kit. Two modes:
#
#   scripts/smoke.sh --self   Anywhere (dev box or CI): syntax checks plus
#                             structural regression checks for every scale
#                             fix and unification rule. Fails on the
#                             pre-fix behavior.
#   scripts/smoke.sh          On the homeserver: bounded seed data, a
#                             throwaway restic round-trip, the duplicate-job
#                             lock, and the two hot paths (DNS, TLS edge)
#                             with fixed probe counts. Prints error count
#                             and latency, uses no production credentials.
# Self-contained on purpose: lib.sh enables `set -e`, which would abort
# this script on the first expected non-zero probe exit.
#
# NOTE on style: never end a pipeline with grep -q in this kit. Under
# `set -o pipefail`, grep -q closes the pipe early on a match, the writer
# dies of SIGPIPE (141) and a TRUE condition reports false. Use here-strings
# (`grep -q pat <<<"$var"`), process substitution, or `[[ ... ]]`. The lint
# check below enforces this across scripts/.
set -uo pipefail

FAILURES=0
SKIPS=0
pass() { printf 'OK    %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; FAILURES=$((FAILURES+1)); }
skip() { printf 'SKIP  %s\n' "$1"; SKIPS=$((SKIPS+1)); }
KIT="$(cd "$(dirname "$0")/.." && pwd)"

# Body of the Nth heredoc in a script that ends with MARKER (default: 1st).
extract_heredoc() { # marker file [occurrence]
  awk -v m="$1" -v n="${3:-1}" '
    index($0, "<<") && index($0, m) { seen++; if (seen == n) { flag = 1; next } }
    flag && $0 == m { exit }
    flag { print }
  ' "$2"
}

if [[ "${1:-}" == "--self" ]]; then
  # ---- syntax ----
  for f in "$KIT"/scripts/*.sh; do
    if bash -n "$f" 2>/tmp/smoke-bash-n.err; then pass "bash -n $f"; else fail "bash -n $f: $(cat /tmp/smoke-bash-n.err)"; fi
  done

  # ---- backup job: duplicate-run lock, bounded output, weekly prune/check ----
  B="$KIT/scripts/08-backup.sh"
  if grep -q 'flock -n 9' "$B"; then pass "08-backup: single-instance flock"; else fail "08-backup: flock missing (duplicate jobs can collide)"; fi
  if grep -q -- '--latest 1' "$B"; then pass "08-backup: bounded snapshot output"; else fail "08-backup: snapshot list is unbounded"; fi
  if grep -q 'HOMESERVER_PRUNE_DAY' "$B"; then pass "08-backup: prune gated by day"; else fail "08-backup: daily prune (cost grows superlinearly)"; fi
  if grep -q -- 'restic check --read-data-subset' "$B"; then pass "08-backup: weekly bounded integrity check"; else fail "08-backup: no integrity check (or unbounded daily check)"; fi
  if grep -q 'HOMESERVER_BACKUP_QUIESCE' "$B" && grep -q 'restart_services' "$B"; then
    pass "08-backup: optional quiesce with restart-on-exit"
  else
    fail "08-backup: quiesce/restart pattern missing"
  fi
  if grep -q "trap 'exit 143' TERM" "$B"; then pass "08-backup: clean drain on SIGTERM"; else fail "08-backup: no TERM handling (stale locks on systemd stop)"; fi

  # ---- the installed backup script must be able to find lib.sh ----
  # 10-backup.timer.sh installs 08-backup.sh as /usr/local/sbin/homeserver-backup
  # where no lib.sh exists next to it. Without a fallback the nightly timer
  # died on the source line every single run (the pro-lineage big bug).
  if grep -q '/usr/local/lib/homeserver/lib.sh' "$B"; then
    pass "08-backup: lib.sh fallback for the installed copy"
  else
    fail "08-backup: installed copy (/usr/local/sbin/homeserver-backup) cannot source lib.sh — nightly backup dies instantly"
  fi
  if grep -q '/usr/local/lib/homeserver/lib.sh' "$KIT/scripts/10-backup.timer.sh"; then
    pass "10-backup.timer: installs lib.sh for the standalone script"
  else
    fail "10-backup.timer: does not install lib.sh"
  fi
  if [[ -f "$KIT/scripts/12-docker-storage.sh" ]] && grep -q 'trap cleanup EXIT' "$KIT/scripts/12-docker-storage.sh"; then
    pass "12-docker-storage: optional migration present with rollback trap"
  else
    fail "12-docker-storage: missing or no rollback trap"
  fi

  # ---- backup unit: explicit TimeoutStartSec (old code inherits 90s) ----
  UNIT_FULL="$(extract_heredoc ENDUNIT "$KIT/scripts/10-backup.timer.sh")"
  UNIT_SVC="$(printf '%s\n' "$UNIT_FULL" | sed -n '/^\[Service\]/,$p')"
  if grep -q 'TimeoutStartSec=' <<<"$UNIT_SVC"; then
    pass "backup unit: TimeoutStartSec explicit"
  else
    fail "backup unit: no TimeoutStartSec (Debian default 90s kills long restic runs)"
  fi
  if command -v systemd-analyze >/dev/null 2>&1; then
    TMPD="$(mktemp -d)"
    printf '%s\n' "$UNIT_FULL" > "$TMPD/homeserver-backup.service"
    OUT="$(systemd-analyze verify "$TMPD/homeserver-backup.service" 2>&1)"
    OUT="$(printf '%s\n' "$OUT" | grep -v 'is not executable: No such file or directory' || true)"
    if [[ -z "$OUT" ]]; then pass "systemd-analyze verify backup unit"; else fail "systemd-analyze verify: $OUT"; fi
    rm -rf "$TMPD"
  else
    skip "systemd-analyze not available"
  fi

  # ---- firewall: one-transaction apply, atomic DOCKER-USER, live ICMP limiter ----
  F="$KIT/scripts/04-firewall.sh"
  NFT_TPL="$(extract_heredoc ENDNFT "$F")"
  FIRST_LINE="$(printf '%s\n' "$NFT_TPL" | grep -v '^#' | head -n1)"
  if [[ "$FIRST_LINE" == "destroy table inet homeserver" ]]; then
    pass "nft: destroy+recreate in one file (atomic apply)"
  else
    fail "nft: apply is not single-transaction (first rule: $FIRST_LINE)"
  fi
  if grep -q 'nft delete table' "$F"; then fail "nft: delete-before-apply still present (host unfiltered window)"; else pass "nft: no delete-before-apply"; fi
  if grep -Eq '^ *ip protocol icmp accept *$' <<<"$NFT_TPL"; then
    fail "nft: blanket 'ip protocol icmp accept' re-enables unlimited ICMP"
  else
    pass "nft: ICMP limiter is actually enforced"
  fi
  if grep -q 'icmp type echo-request limit rate' <<<"$NFT_TPL"; then
    pass "nft: echo-request limiter present"
  else
    fail "nft: echo-request limiter missing"
  fi
  DU="$(extract_heredoc ENDDU "$F")"
  if grep -q 'iptables-restore --noflush' <<<"$DU"; then
    pass "DOCKER-USER: atomic replace via iptables-restore --noflush"
  else
    fail "DOCKER-USER: not atomic"
  fi
  if grep -q 'iptables -F DOCKER-USER' <<<"$DU"; then
    fail "DOCKER-USER: flush+append still present (empty-chain window)"
  else
    pass "DOCKER-USER: no flush+append"
  fi

  # ---- firewall boot ordering: input early, DOCKER-USER after docker ----
  FW_UNIT="$(extract_heredoc ENDUNIT "$F")"
  if grep -q 'Before=network.target docker.service' <<<"$FW_UNIT" \
     && grep -q 'DefaultDependencies=no' <<<"$FW_UNIT"; then
    pass "firewall unit: input table before network and docker at boot"
  else
    fail "firewall unit: runs after docker at boot (unfiltered window every boot)"
  fi
  DU_UNIT="$(extract_heredoc ENDUNIT "$F" 2)"
  if grep -q 'After=docker.service' <<<"$DU_UNIT"; then
    pass "docker-user unit: ordered after docker.service"
  else
    fail "docker-user unit: missing or not ordered after docker"
  fi
  if command -v systemd-analyze >/dev/null 2>&1; then
    TMPD="$(mktemp -d)"
    printf '%s\n' "$FW_UNIT" > "$TMPD/homeserver-firewall.service"
    printf '%s\n' "$DU_UNIT" > "$TMPD/homeserver-docker-user.service"
    OUT="$(systemd-analyze verify "$TMPD"/*.service 2>&1)"
    OUT="$(printf '%s\n' "$OUT" | grep -v 'is not executable: No such file or directory' || true)"
    if [[ -z "$OUT" ]]; then pass "systemd-analyze verify firewall units"; else fail "systemd-analyze verify (firewall): $OUT"; fi
    rm -rf "$TMPD"
  else
    skip "systemd-analyze not available"
  fi
  if command -v nft >/dev/null 2>&1; then
    RENDERED="$(mktemp)"
    printf '%s\n' "$NFT_TPL" | sed -e 's/\$LAN_IF/eth0/g' -e 's#\$LAN_NET#192.168.0.0/24#g' > "$RENDERED"
    if nft -c -f "$RENDERED" 2>/tmp/smoke-nft.err; then pass "nft -c on rendered template"; else fail "nft -c: $(head -n2 /tmp/smoke-nft.err)"; fi
    rm -f "$RENDERED"
  else
    skip "nft -c not run here: $(command -v nft 2>&1 || echo 'nft: command not found')"
  fi

  # ---- firewall: DHCP client replies must be explicit (policy drop) ----
  # The host is a DHCP client (README asks for a reservation). Broadcast
  # replies must not depend on conntrack matching the request half of the
  # flow: losing them at boot/renewal silently unbinds the IP.
  if grep -q 'udp dport 68' <<<"$NFT_TPL"; then
    pass "nft: DHCPv4 client replies explicitly allowed"
  else
    fail "nft: no DHCPv4 reply rule (host can lose its IP at lease renewal)"
  fi
  if grep -q 'udp dport 546' <<<"$NFT_TPL"; then
    pass "nft: DHCPv6 client replies explicitly allowed"
  else
    fail "nft: no DHCPv6 reply rule"
  fi

  # ---- fail2ban: samba jail must actually match the log files ----
  # fail2ban does not expand samba's %m macro; a literal "log.%m" path
  # matches nothing and the jail silently monitors no file.
  FB="$KIT/config/fail2ban-homeserver.conf"
  if grep -qE '^logpath.*%m' "$FB"; then
    fail "fail2ban: jail logpath uses samba's %m macro (monitors nothing)"
  else
    pass "fail2ban: no literal %m in jail logpath"
  fi
  if grep -q 'logpath = /var/log/samba/log\.\*' "$FB"; then
    pass "fail2ban: samba logpath glob matches per-client logs"
  else
    fail "fail2ban: samba logpath does not match /var/log/samba/log.%m files"
  fi
  if grep -q '^ignoreip' "$FB"; then
    pass "fail2ban: ignoreip protects local automation from self-bans"
  else
    fail "fail2ban: no ignoreip (health probes can ban the host itself)"
  fi

  # ---- Caddy: bounded upstream transport + body caps ----
  C="$KIT/compose/caddy/Caddyfile"
  if grep -q 'dial_timeout 5s' "$C" && grep -q 'response_header_timeout 30s' "$C"; then
    pass "Caddyfile: upstream dial + response header timeouts"
  else
    fail "Caddyfile: upstream transport unbounded"
  fi
  if grep -q 'request_body' "$C" && grep -q 'max_size' "$C"; then
    pass "Caddyfile: request body caps at the only ingress"
  else
    fail "Caddyfile: no request body caps (unbounded uploads at the edge)"
  fi
  if command -v caddy >/dev/null 2>&1; then
    if caddy validate --adapter caddyfile --config "$C" >/tmp/smoke-caddy.log 2>&1; then
      pass "caddy validate"
    else
      fail "caddy validate: $(tail -n1 /tmp/smoke-caddy.log)"
    fi
  else
    skip "caddy validate not run here: caddy not found"
  fi

  # ---- deploy: bounded pull, bounded wait, DNS cache knob ----
  D="$KIT/scripts/06-deploy.sh"
  if grep -q 'timeout "$PULL_TIMEOUT" docker compose pull' "$D"; then pass "deploy: pull bounded by timeout"; else fail "deploy: docker compose pull unbounded"; fi
  if grep -q -- '--wait --wait-timeout' "$D"; then pass "deploy: up --wait bounded"; else fail "deploy: up returns before stack is ready or hangs unbounded"; fi
  if grep -q 'cache_size: ${AG_CACHE_SIZE:-33554432}' "$D"; then pass "deploy: AdGuard cache 32MB default"; else fail "deploy: AdGuard cache stuck at 4MB"; fi

  # ---- compose: bounded shutdown + image pin knobs ----
  Y="$KIT/compose/compose.yaml"
  if grep -q 'stop_grace_period: 10s' "$Y" && grep -q 'stop_grace_period: 60s' "$Y"; then
    pass "compose: bounded shutdown (10s default, 60s syncthing)"
  else
    fail "compose: explicit shutdown drain missing"
  fi
  IMG_KNOBS="$(grep -c 'image: ${' "$Y")"
  if (( IMG_KNOBS >= 10 )); then pass "compose: all $IMG_KNOBS images are env knobs"; else fail "compose: only $IMG_KNOBS/13 images are env knobs"; fi
  if grep -q 'CADDY_IMAGE=' "$KIT/compose/.env.example"; then pass ".env.example: image pin entries"; else fail ".env.example: image pin entries missing"; fi
  if grep -q 'EDGE_SUBNET' "$KIT/compose/.env.example"; then pass ".env.example: EDGE_SUBNET knob documented"; else fail ".env.example: EDGE_SUBNET missing (compose pin is undiscoverable)"; fi
  if grep -q 'HOMESERVER_PRUNE_DAY' "$KIT/config/homeserver.conf.example"; then pass "config: homeserver.conf.example documents knobs"; else fail "config: homeserver.conf.example missing knobs"; fi

  # ---- compose: real readiness (healthchecks behind up --wait) ----
  HC_N="$(grep -c 'healthcheck:' "$Y" || true)"
  if (( HC_N >= 10 )); then
    pass "compose: $HC_N healthchecks (up --wait means answering, not just running)"
  else
    fail "compose: only $HC_N healthchecks; --wait cannot mean ready"
  fi
  if grep -q 'condition: service_healthy' "$Y"; then
    pass "compose: socket consumers gated on proxy health"
  else
    fail "compose: no service_healthy ordering for socket-proxy consumers"
  fi
  CADDY_BODY="$(awk '/^  caddy:$/ {flag=1; next} flag && /^  [a-zA-Z0-9_-]+:$/ {exit} flag {print}' "$Y")"
  if grep -q 'condition: service_started' <<<"$CADDY_BODY"; then
    pass "compose: caddy edge decoupled from upstream health (service_started)"
  else
    fail "compose: caddy gated on a dashboard's health (edge must start first)"
  fi

  # Every reverse_proxy target except host.docker.internal must be on edge
  # (or host network for syncthing). AdGuard previously lacked networks: [edge]
  # so dns.hs.lan always failed after deploy. diun is socket-only on purpose:
  # it has no ingress and only talks to the socket proxy.
  EDGE_OK=1
  for svc in caddy homepage portainer uptime-kuma vaultwarden filebrowser dozzle beszel adguard; do
    BODY="$(awk -v s="$svc" '
      $0 ~ "^  "s":$" {flag=1; next}
      flag && $0 ~ /^  [a-zA-Z0-9_-]+:$/ {exit}
      flag {print}
    ' "$Y")"
    if ! grep -q 'networks:.*edge' <<<"$BODY"; then
      fail "compose: $svc missing edge network membership"
      EDGE_OK=0
    fi
  done
  if [[ "$EDGE_OK" -eq 1 ]]; then pass "compose: all edge-proxied services join homeserver_edge"; fi
  SP="$(awk '
    $0 ~ /^  socket-proxy:$/ {flag=1; next}
    flag && $0 ~ /^  [a-zA-Z0-9_-]+:$/ {exit}
    flag {print}
  ' "$Y")"
  if grep -q 'networks: \[socket\]' <<<"$SP"; then
    pass "compose: socket-proxy isolated on internal socket network"
  else
    fail "compose: socket-proxy must use internal socket network"
  fi
  if grep -q 'tcp://socket-proxy:2375' "$Y"; then
    pass "compose: Portainer uses socket-proxy not raw docker.sock bind"
  else
    fail "compose: Portainer still mounts raw docker.sock"
  fi
  if [[ -f "$KIT/compose/panel/index.html" ]]; then
    pass "panel: control plane assets present"
  else
    fail "panel: control plane assets missing"
  fi
  if grep -q 'panel.hs.lan' "$KIT/compose/caddy/Caddyfile"; then
    pass "caddy: panel.hs.lan site defined"
  else
    fail "caddy: panel.hs.lan missing"
  fi
  if grep -q 'cockpit.hs.lan' "$KIT/compose/caddy/Caddyfile"; then
    pass "caddy: cockpit.hs.lan site defined"
  else
    fail "caddy: cockpit.hs.lan missing"
  fi
  if grep -q '9090' "$KIT/scripts/04-firewall.sh"; then
    pass "firewall: cockpit 9090 allowed from LAN/Tailscale"
  else
    fail "firewall: cockpit port 9090 not opened on input"
  fi
  if [[ -f "$KIT/scripts/20-update-stack.sh" && -f "$KIT/scripts/15-security-audit.sh" && -f "$KIT/scripts/21-health-report.sh" ]]; then
    pass "ops: update/audit/health scripts present"
  else
    fail "ops: missing automation scripts"
  fi
  if grep -q 'network_mode: host' <<<"$(awk '
    $0 ~ /^  syncthing:$/ {flag=1; next}
    flag && $0 ~ /^  [a-zA-Z0-9_-]+:$/ {exit}
    flag {print}
  ' "$Y")"; then
    pass "compose: syncthing remains host-networked"
  else
    fail "compose: syncthing must use network_mode: host for discovery/QUIC"
  fi

  # ---- Caddy->host proxies must pass the input firewall ----
  # Caddy reaches host.docker.internal:8384/9090 (sync + cockpit proxies)
  # via the docker bridge gateway; those packets arrive on br-<edge>, not
  # on $LAN_IF, so the input table needs an explicit edge-subnet rule with
  # a PINNED subnet (02-docker.sh fixes the pools, compose.yaml pins
  # homeserver_edge to EDGE_SUBNET).
  if grep -q 'ip saddr \$EDGE_SUBNET tcp dport { 8384, 9090 } accept' <<<"$NFT_TPL"; then
    pass "nft: edge-subnet rule for Caddy->host 8384/9090 proxies"
  else
    fail "nft: sync/cockpit proxies unreachable (no pinned edge-subnet rule)"
  fi
  if grep -Eq 'ip saddr (10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.) *tcp dport' <<<"$NFT_TPL"; then
    fail "nft: over-broad private-range accept rule for host ports"
  else
    pass "nft: host-port rules scoped to exact sources"
  fi
  if grep -q 'EDGE_SUBNET=172.30.0.0/24' "$KIT/scripts/02-docker.sh" \
     && grep -q 'default-address-pools' "$KIT/scripts/02-docker.sh"; then
    pass "02-docker: fixed pools + EDGE_SUBNET recorded"
  else
    fail "02-docker: edge subnet not fixed (firewall rule cannot match)"
  fi
  # The EDGE_SUBNET write block must appear exactly once (it was once
  # copy-pasted twice; harmless but a drift trap on edit).
  EDGE_N="$(grep -c '^EDGE_SUBNET=172\.30\.0\.0/24$' "$KIT/scripts/02-docker.sh" || true)"
  if [[ "$EDGE_N" -eq 1 ]]; then
    pass "02-docker: EDGE_SUBNET recorded exactly once"
  else
    fail "02-docker: EDGE_SUBNET assignment duplicated ($EDGE_N copies)"
  fi
  if grep -qF "grep -E '^(HOMESERVER_|AG_|RESTIC_|SMOKE_|EDGE_)'" "$KIT/scripts/01-base.sh"; then
    pass "01-base: EDGE_SUBNET survives config re-runs"
  else
    fail "01-base: re-run drops EDGE_SUBNET from /etc/homeserver.conf"
  fi
  if grep -q 'subnet: ${EDGE_SUBNET:-172.30.0.0/24}' "$Y"; then
    pass "compose: edge network subnet pinned"
  else
    fail "compose: edge network subnet not pinned"
  fi

  # ---- 01-base.sh: timezone check must not pipe into a quiet grep ----
  # The old `timedatectl list-timezones` piped into grep -qx under pipefail
  # could reject a VALID timezone when grep closed the pipe early (141).
  if grep -q '< <(timedatectl list-timezones' "$KIT/scripts/01-base.sh"; then
    pass "01-base: timezone check isolates the writer (process substitution)"
  else
    fail "01-base: timezone check pipes into grep -q (valid tz can be rejected)"
  fi

  # ---- DOCKER-USER: fail closed when docker is up but the chain is absent ----
  if grep -q 'fail_closed' <<<"$DU"; then
    pass "DOCKER-USER: fail-closed when chain missing but docker active"
  else
    fail "DOCKER-USER: missing chain is silently ignored while ports are open"
  fi

  # ---- docker.sock: only the proxy (and the documented beszel-agent) mounts it ----
  SOCK_MOUNTS="$(grep -c '/var/run/docker.sock' "$Y")"
  if (( SOCK_MOUNTS == 2 )); then
    pass "compose: docker.sock mounted only by socket-proxy + beszel-agent"
  else
    fail "compose: expected 2 docker.sock mounts (proxy + agent), found $SOCK_MOUNTS"
  fi
  for pair in 'homepage:socket-proxy' 'dozzle:DOZZLE_REMOTE_HOST: tcp://socket-proxy:2375' 'diun:DIUN_PROVIDERS_DOCKER_ENDPOINT: tcp://socket-proxy:2375'; do
    svc="${pair%%:*}"
    needle="${pair#*:}"
    BODY="$(awk -v s="$svc" '
      $0 ~ "^  "s":$" {flag=1; next}
      flag && $0 ~ /^  [a-zA-Z0-9_-]+:$/ {exit}
      flag {print}
    ' "$Y")"
    if grep -qF -- "$needle" <<<"$BODY"; then
      pass "compose: $svc reads docker via socket-proxy"
    else
      fail "compose: $svc still mounts docker.sock or misses proxy config"
    fi
  done
  if grep -q 'host: socket-proxy' "$KIT/compose/homepage/docker.yaml" && grep -q 'port: 2375' "$KIT/compose/homepage/docker.yaml"; then
    pass "homepage: docker.yaml points at the socket proxy"
  else
    fail "homepage: docker.yaml still uses a raw socket path"
  fi

  # ---- edge :80 redirect must preserve the host ----
  if grep -q 'redir https://{host}{uri} permanent' "$C"; then
    pass "caddy: :80 redirect preserves hostname"
  else
    fail "caddy: :80 redirect hijacks every vhost to panel.hs.lan"
  fi

  # ---- backup: restore-critical paths + no reboot overlap ----
  if grep -q '/etc/homeserver.conf' "$B"; then
    pass "08-backup: /etc/homeserver.conf archived"
  else
    fail "08-backup: /etc/homeserver.conf not in backup set"
  fi
  # CA copy runs via `docker cp` on the running container: no image pull at
  # 02:30, no CADDY_IMAGE knob to drift from the deployed compose pin.
  if grep -q 'docker cp caddy:/data/caddy' "$B" && ! grep -q 'docker run' "$B"; then
    pass "08-backup: Caddy CA archived via docker cp (no image pull in the job)"
  else
    fail "08-backup: CA copy must use docker cp on the running caddy container"
  fi
  # The ERR trap must capture $? BEFORE any command substitution in the same
  # trap string runs; otherwise every failure logs "(exit code 0)".
  if grep -q 'rc=\$?' "$B"; then
    pass "08-backup: ERR trap captures the real exit code"
  else
    fail "08-backup: ERR trap logs '(exit code 0)' on failure (\$? clobbered)"
  fi
  TIMER="$(extract_heredoc ENDUNIT "$KIT/scripts/10-backup.timer.sh" 2)"
  if grep -q 'OnCalendar=\*-\*-\* 02:30:00' <<<"$TIMER"; then
    pass "backup timer: 02:30 (clear of the 04:15 reboot window)"
  else
    fail "backup timer: overlaps the unattended-upgrades reboot window"
  fi

  # ---- deploy: AdGuard first boot + FileBrowser CLI db path ----
  if grep -q 'https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt' "$D"; then
    pass "deploy: AdGuard ships an initial blocklist filter"
  else
    fail "deploy: AdGuard starts with zero filters"
  fi
  AG_BLOCK="$(awk '/upstream_dns:/{flag=1; next} /^  [a-z_]+:/{flag=0} flag && /- /{print}' "$D")"
  if grep -qv '^ *- https://' <<<"$AG_BLOCK"; then
    fail "deploy: AdGuard upstreams include plaintext DNS"
  else
    pass "deploy: AdGuard upstreams are DoH-only"
  fi
  if grep -q -- '-d /config/filebrowser.db' "$D"; then
    pass "deploy: FileBrowser CLI uses the linuxserver db path"
  else
    fail "deploy: FileBrowser password set uses the wrong db path"
  fi
  if grep -q 'VAULTWARDEN_SIGNUPS_ALLOWED' "$D" && grep -q 'VAULTWARDEN_SIGNUPS_ALLOWED' "$Y" && grep -q 'VAULTWARDEN_SIGNUPS_ALLOWED' "$KIT/compose/.env.example"; then
    pass "vaultwarden: signup close-out knob wired (deploy+compose+env)"
  else
    fail "vaultwarden: SIGNUPS_ALLOWED hardcoded true"
  fi

  # ---- ops: update rollback reference + bounded CA export ----
  U="$KIT/scripts/20-update-stack.sh"
  if grep -q 'docker compose config --images' "$U" && grep -q '/var/log/homeserver/updates' "$U"; then
    pass "update-stack: pre/post image inventory recorded for rollback"
  else
    fail "update-stack: no rollback reference recorded"
  fi
  if grep -q -- '--backup' "$U"; then
    pass "update-stack: optional pre-update backup"
  else
    fail "update-stack: no way to snapshot before updating"
  fi
  if grep -q 'docker cp caddy:/data/caddy/pki' "$KIT/scripts/09-export-ca.sh" && grep -q 'sleep 3' "$KIT/scripts/09-export-ca.sh"; then
    pass "09-export-ca: bounded retry around docker cp"
  else
    fail "09-export-ca: no bounded retry (deploy-time race with PKI init)"
  fi
  if grep -q 'command -v docker' "$KIT/scripts/07-check.sh"; then
    pass "07-check: docker section guarded"
  else
    fail "07-check: dies on hosts without docker"
  fi
  if grep -q 'TimeoutStartSec' "$KIT/scripts/25-health.timer.sh"; then
    pass "health unit: TimeoutStartSec explicit"
  else
    fail "health unit: inherits the 90s default"
  fi

  # ---- panel claims must match the actual fail2ban jails ----
  if grep -q 'fail2ban: SSH + Caddy' "$KIT/compose/panel/index.html"; then
    fail "panel: claims a Caddy fail2ban jail (config has none)"
  else
    pass "panel: fail2ban claims match the jail config"
  fi

  # ---- lint: quiet greps must not end pipelines anywhere in scripts/ ----
  # Under pipefail these are SIGPIPE races: a TRUE match can report false
  # (and vice versa) depending on write timing. This is the enforced style.
  if grep -REn '\|[[:space:]]*grep[[:space:]]+-[A-Za-z]*q' "$KIT/scripts" >/dev/null 2>&1; then
    fail "lint: quiet-grep pipelines remain (SIGPIPE race under pipefail)"
    grep -REn '\|[[:space:]]*grep[[:space:]]+-[A-Za-z]*q' "$KIT/scripts" | head -n 5
  else
    pass "lint: no quiet-grep pipelines in scripts/"
  fi

  # ---- reference/ generations must stay complete (MANIFEST_FA contract) ----
  for gen in kit/homeserver-kit strengthened v2/homeserver-kit-v2 pro/homeserver-pro; do
    if [[ -d "$KIT/reference/$gen" ]]; then
      pass "reference: $gen present"
    else
      fail "reference: $gen missing (MANIFEST_FA says all four generations are kept)"
    fi
  done

  # ---- readiness mode + ssh-key-only + restore doc ----
  if grep -q -- '--ready' "$KIT/scripts/07-check.sh"; then pass "07-check: readiness mode present"; else fail "07-check: no readiness mode"; fi
  if [[ -f "$KIT/scripts/50-ssh-key-only.sh" ]] && grep -q 'I_TESTED_KEY_LOGIN' "$KIT/scripts/50-ssh-key-only.sh" && grep -q 'rollback' "$KIT/scripts/50-ssh-key-only.sh"; then
    pass "50-ssh-key-only: confirmed + rollback pattern"
  else
    fail "50-ssh-key-only: missing or unsafe (no confirmation/rollback)"
  fi
  if [[ -f "$KIT/docs/RESTORE_FA.md" ]]; then pass "docs: restore guide present"; else fail "docs: restore guide missing"; fi
  if grep -q 'homeserver-docker-user' "$KIT/scripts/07-check.sh"; then pass "07-check: docker-user unit monitored"; else fail "07-check: docker-user unit not monitored"; fi

  # ---- behavioral: duplicate job must not both run ----
  LOCKF="$(mktemp)"
  ( flock -n 9 || exit 42
    sleep 1 ) 9>"$LOCKF" & CHILD=$!
  sleep 0.2
  ( flock -n 9 || exit 42 ) 9>"$LOCKF"; SECOND=$?
  wait "$CHILD"; FIRST=$?
  if [[ "$FIRST" -eq 0 && "$SECOND" -eq 42 ]]; then pass "duplicate-job lock: second run rejected"; else fail "duplicate-job lock: first=$FIRST second=$SECOND"; fi
  rm -f "$LOCKF"

  printf '\nself-check: %d failure(s), %d skipped\n' "$FAILURES" "$SKIPS"
  [[ "$FAILURES" -eq 0 ]]
  exit $?
fi

# ============ on-server mode ============
: "${SMOKE_N:=20}"          # probes per hot path (cap 100)
: "${SMOKE_SEED:=200}"      # seed files for the restic round-trip (cap 2000)
[[ "$SMOKE_N" -le 100 ]] || SMOKE_N=100
[[ "$SMOKE_SEED" -le 2000 ]] || SMOKE_SEED=2000

printf '==> smoke: %d probes per hot path, %d seed files\n' "$SMOKE_N" "$SMOKE_SEED"

# ---- duplicate-job lock (live, uses the real lock path) ----
LOCK=/run/lock/homeserver-backup.lock
mkdir -p /run/lock 2>/dev/null || true
( flock -n 9 || exit 42; sleep 1 ) 9>"$LOCK" & CHILD=$!
sleep 0.2
( flock -n 9 || exit 42 ) 9>"$LOCK"; SECOND=$?
wait "$CHILD"; FIRST=$?
if [[ "$FIRST" -eq 0 && "$SECOND" -eq 42 ]]; then pass "duplicate backup rejected while one is running"; else fail "duplicate-job lock: first=$FIRST second=$SECOND"; fi

# ---- bounded seed data + throwaway restic round-trip ----
if command -v restic >/dev/null 2>&1; then
  TMPD="$(mktemp -d)"
  trap 'rm -rf "$TMPD"' EXIT
  mkdir -p "$TMPD/seed"
  for i in $(seq 1 "$SMOKE_SEED"); do printf 'smoke %d\n' "$i" > "$TMPD/seed/file-$i"; done
  export RESTIC_REPOSITORY="$TMPD/repo" RESTIC_PASSWORD_FILE="$TMPD/pass"
  openssl rand -base64 24 > "$TMPD/pass"
  START="$(date +%s)"
  if timeout 300 restic init >/dev/null 2>&1 \
     && timeout 300 restic backup "$TMPD/seed" --tag smoke >/dev/null 2>&1 \
     && timeout 300 restic snapshots --tag smoke --latest 1 >/dev/null 2>&1; then
    pass "restic round-trip on $SMOKE_SEED seed files in $(( $(date +%s) - START ))s"
  else
    fail "restic round-trip failed or timed out after $(( $(date +%s) - START ))s"
  fi
else
  skip "restic not installed: $(command -v restic 2>&1 || echo 'restic: command not found')"
fi

# ---- hot path: DNS via AdGuard ----
dns_errors=0; dns_total=0; dns_max=0
if command -v dig >/dev/null 2>&1; then
  for _ in $(seq 1 "$SMOKE_N"); do
    out="$(dig +time=2 +tries=1 +stats @127.0.0.1 home.hs.lan 2>/dev/null)"
    ms="$(printf '%s\n' "$out" | awk '/Query time:/{print $4}')"
    if grep -q '^home\.hs\.lan\..*[0-9]' <<<"$out"; then
      dns_total=$((dns_total + ms)); (( ms > dns_max )) && dns_max=$ms
    else
      dns_errors=$((dns_errors+1))
    fi
  done
  ok=$((SMOKE_N - dns_errors))
  if (( ok > 0 )); then
    printf 'dns:  %d/%d ok, avg %d ms, max %d ms\n' "$ok" "$SMOKE_N" "$((dns_total / ok))" "$dns_max"
  else
    printf 'dns:  0/%d ok\n' "$SMOKE_N"
  fi
  if [[ "$dns_errors" -eq 0 ]]; then pass "dns hot path"; else fail "dns hot path: $dns_errors error(s)"; fi
else
  skip "dig not installed"
fi

# ---- hot path: TLS edge + one upstream ----
http_errors=0; http_total=0; http_max=0
if command -v curl >/dev/null 2>&1; then
  for _ in $(seq 1 "$SMOKE_N"); do
    t0="$(date +%s%N)"
    code="$(curl -sk --max-time 5 --resolve home.hs.lan:443:127.0.0.1 \
      -o /dev/null -w '%{http_code}' https://home.hs.lan/ 2>/dev/null || true)"
    t1="$(date +%s%N)"
    case "$code" in
      2*|3*|401)
        ms=$(( (t1 - t0) / 1000000 ))
        http_total=$((http_total + ms)); (( ms > http_max )) && http_max=$ms
        ;;
      *) http_errors=$((http_errors+1)) ;;
    esac
  done
  ok=$((SMOKE_N - http_errors))
  if (( ok > 0 )); then
    printf 'edge: %d/%d ok, avg %d ms, max %d ms\n' "$ok" "$SMOKE_N" "$((http_total / ok))" "$http_max"
  else
    printf 'edge: 0/%d ok\n' "$SMOKE_N"
  fi
  if [[ "$http_errors" -eq 0 ]]; then pass "edge hot path"; else fail "edge hot path: $http_errors error(s)"; fi
else
  skip "curl not installed"
fi

printf '\nsmoke: %d failure(s), %d skipped\n' "$FAILURES" "$SKIPS"
[[ "$FAILURES" -eq 0 ]]
exit $?
