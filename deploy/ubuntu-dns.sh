#!/usr/bin/env bash
# =============================================================================
# OneMarketStartup local DNS setup (Option 2, "in Ubuntu").
#
# Installs dnsmasq on THIS server so every device on the LAN can resolve the
# bare name `onemarketstartup` -> this server's LAN IP. Then you point your router's DHCP
# DNS setting at this server (one step, printed at the end) so all devices pick
# it up automatically.
#
# Safe ordering: dnsmasq is installed, configured, started and VERIFIED before we
# touch systemd-resolved or /etc/resolv.conf — so if dnsmasq fails, the box's own
# DNS is left intact. Handles the Ubuntu wrinkle where dnsmasq-base ships the
# binary but /etc/dnsmasq.d/ only exists once the full `dnsmasq` package is
# installed.
#
# Run on the server:  sudo bash deploy/ubuntu-dns.sh
# Compatible with: Ubuntu 22.04+, dnsmasq, ufw.
# =============================================================================
set -Eeuo pipefail

[[ ${EUID} -eq 0 ]] || { echo "Run as root:  sudo bash deploy/ubuntu-dns.sh"; exit 1; }

NAME="onemarketstartup.com"
# All names that should resolve to this box. onemarketstartup.com is a PRIVATE lab name (LAN
# only), NOT the public internet domain — see deploy/onemarketstartup.conf.
ALIASES="www.onemarketstartup.com onemarketstartup onemarketstartup.local"
RESOLVED_CONF="/etc/systemd/resolved.conf"
DNSMASQ_DROPIN_DIR="/etc/dnsmasq.d"
DNSMASQ_DROPIN="${DNSMASQ_DROPIN_DIR}/onemarketstartup"
UPSTREAM_FILE="/run/systemd/resolve/resolv.conf"

log()  { printf '>> %s\n' "$*"; }
warn() { printf '!! %s\n' "$*" >&2; }

# --- detect the LAN IP --------------------------------------------------------
LAN_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
if [[ -z "$LAN_IP" ]]; then
  warn "could not detect a LAN IP (hostname -I empty)."
  warn "set LAN_IP manually at the top of this script and re-run."
  exit 1
fi
log "server LAN IP: $LAN_IP"
log "serving name : $NAME ($ALIASES) -> $LAN_IP"

# --- 1. install the FULL dnsmasq package --------------------------------------
# NOTE: `command -v dnsmasq` is not enough — dnsmasq-base ships the binary but
# not /etc/dnsmasq.d/. Check the package itself. DNS still works at this point
# (we haven't touched resolv.conf yet), so apt can resolve.
if ! dpkg -s dnsmasq >/dev/null 2>&1; then
  log "installing dnsmasq package"
  apt-get update -y
  DEBIAN_FRONTEND=noninteractive apt-get install -y dnsmasq
fi
install -d -m 0755 "$DNSMASQ_DROPIN_DIR"

# --- 2. /etc/hosts entry (dnsmasq serves names from /etc/hosts) ---------------
log "adding $NAME + aliases -> $LAN_IP to /etc/hosts"
tmp="$(mktemp)"
# Drop any prior line that already maps one of our names, so re-runs don't duplicate.
grep -vE "[[:space:]](onemarketstartup\.com|www\.onemarketstartup\.com|onemarketstartup|onemarketstartup\.local)([[:space:]]|$)" /etc/hosts > "$tmp" || true
echo "$LAN_IP $NAME $ALIASES" >> "$tmp"
cat "$tmp" > /etc/hosts
rm -f "$tmp"

# --- 3. dnsmasq config --------------------------------------------------------
# Forward unknown queries upstream. Prefer systemd-resolved's captured list;
# otherwise hardcode public resolvers as a safety net.
log "writing $DNSMASQ_DROPIN"
{
  echo "# OneMarketStartup local DNS. Serves \`onemarketstartup\` (and /etc/hosts) to the LAN."
  echo "# Bind only the LAN + loopback so we never fight other resolvers."
  echo "listen-address=${LAN_IP},127.0.0.1"
  echo "bind-interfaces"
  echo "domain-needed"
  echo "bogus-priv"
  echo "no-resolv"
  if [[ -f "$UPSTREAM_FILE" ]]; then
    echo "resolv-file=${UPSTREAM_FILE}"
  else
    echo "server=8.8.8.8"
    echo "server=1.1.1.1"
  fi
  echo "cache-size=1000"
} > "$DNSMASQ_DROPIN"

# --- 4. start dnsmasq and VERIFY (before touching system DNS) -----------------
log "enabling + restarting dnsmasq"
systemctl enable dnsmasq >/dev/null 2>&1 || true
systemctl restart dnsmasq
sleep 1
if ! systemctl is-active --quiet dnsmasq; then
  warn "dnsmasq did not come up — common cause: port 53 already in use."
  warn "check:  ss -lunp | grep ':53 '   and   journalctl -u dnsmasq -n 30"
  systemctl status dnsmasq --no-pager || true
  warn "System DNS was NOT changed — your box still resolves normally."
  exit 1
fi

# --- 5. NOW switch the box's own resolver to dnsmasq --------------------------
# Disable systemd-resolved's stub on 127.0.0.53:53 (frees port 53 for dnsmasq)
# and point /etc/resolv.conf at 127.0.0.1. /run/systemd/resolve/resolv.conf still
# carries the real upstream list, which dnsmasq reads via resolv-file= above.
if systemctl is-active --quiet systemd-resolved 2>/dev/null; then
  log "disabling systemd-resolved stub listener (freeing port 53)"
  if [[ -f "$RESOLVED_CONF" ]] && grep -q '^[#[:space:]]*DNSStubListener=' "$RESOLVED_CONF"; then
    sed -i 's/^[#[:space:]]*DNSStubListener=.*/DNSStubListener=no/' "$RESOLVED_CONF"
  else
    printf '\nDNSStubListener=no\n' >> "$RESOLVED_CONF"
  fi
  systemctl restart systemd-resolved
  sleep 1
fi

log "pointing /etc/resolv.conf at dnsmasq (127.0.0.1)"
cat > /etc/resolv.conf <<EOF
# Managed by deploy/ubuntu-dns.sh — dnsmasq is the local resolver.
nameserver 127.0.0.1
EOF

# --- 6. firewall: allow DNS (53 udp+tcp) from LAN ranges ----------------------
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q 'Status: active'; then
  log "opening UFW for DNS from LAN ranges"
  for proto in udp tcp; do
    ufw allow from 10.0.0.0/8     to any port 53 proto "$proto" >/dev/null 2>&1 || true
    ufw allow from 172.16.0.0/12  to any port 53 proto "$proto" >/dev/null 2>&1 || true
    ufw allow from 192.168.0.0/16 to any port 53 proto "$proto" >/dev/null 2>&1 || true
  done
else
  warn "ufw not active — DNS port 53 is open by default. Secure it if needed."
fi

# --- 7. verify locally --------------------------------------------------------
log "verifying local resolution"
if command -v dig >/dev/null 2>&1; then
  ans="$(dig +short +time=2 +tries=1 "$NAME" @127.0.0.1 2>/dev/null || true)"
else
  ans="$(getent hosts "$NAME" 2>/dev/null | awk '{print $1}' || true)"
fi
if [[ "$ans" == "$LAN_IP" ]]; then
  printf '\n  \xe2\x9c\x93 %s resolves to %s (locally)\n\n' "$NAME" "$LAN_IP"
else
  warn "local lookup returned '$ans' (expected $LAN_IP). Check: journalctl -u dnsmasq -n 30"
fi

# --- 8. the one router step ---------------------------------------------------
cat <<EOF
============================================================
  dnsmasq is running. ONE step left (on your router):

  In your router's admin page, set the DHCP DNS server to this box:
      ${LAN_IP}
  (Often under: LAN > DHCP Server > "DNS Server" / "Primary DNS".
   Some routers list it under Network Settings > DHCP.)

  Then renew DHCP on each device (toggle Wi-Fi, or:
   Windows:  ipconfig /renew   |   Linux:  sudo dhclient -r && sudo dhclient
   macOS:    System Settings > Wi-Fi > Details > TCP/IP > Renew DHCP Lease)

  After that, from any device on the LAN:
      http://${NAME}/      (also http://www.${NAME}/  and  http://onemarketstartup/)

  Shortcut for just THIS Windows PC (no router change needed):
      Add this line to C:\\Windows\\System32\\drivers\\etc\\hosts :
          ${LAN_IP}  ${NAME} ${ALIASES}
============================================================
EOF