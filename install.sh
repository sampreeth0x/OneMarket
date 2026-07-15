#!/usr/bin/env bash
# =============================================================================
# OneMarketStartup — one-shot installer.
#
# Copy this whole repo folder to the Ubuntu server, then run:
#     sudo bash install.sh
#
# It does EVERYTHING:
#   [1/2] deploy/ubuntu-setup.sh — installs Apache + PHP + MySQL + Node, imports
#         the schema, creates the `onemarketstartup` DB user, configures the Apache
#         reverse-proxy vhost, registers the onemarketstartup-api systemd service, and
#         opens LAN-only firewall ports. (Re-runnable: reuses the saved DB
#         password and skips re-importing the schema if products already exist.)
#   [2/2] deploy/ubuntu-dns.sh   — sets up dnsmasq so http://onemarketstartup.com/ resolves
#         to this server across the LAN (then you set router DHCP DNS once).
#
# After this, the site is live and auto-starts on boot. To run the API in the
# foreground instead, use start.sh:
#     sudo systemctl stop onemarketstartup-api && sudo bash start.sh
#
# Compatible with: Ubuntu 22.04+, MySQL 8, Apache2, Node.js 16+.
# =============================================================================
set -Eeuo pipefail

[[ ${EUID} -eq 0 ]] || { echo "Run as root:  sudo bash install.sh"; exit 1; }

REPO="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
SETUP="$REPO/deploy/ubuntu-setup.sh"
DNS="$REPO/deploy/ubuntu-dns.sh"

[[ -f "$SETUP" ]] || { echo "Missing $SETUP — run install.sh from the repo root."; exit 1; }
[[ -f "$DNS"   ]] || { echo "Missing $DNS — run install.sh from the repo root."; exit 1; }

printf '====================================\n'
printf ' OneMarketStartup installer\n'
printf '====================================\n'

printf '\n>> [1/2] System setup: packages, DB, Apache, systemd, firewall\n'
bash "$SETUP"

printf '\n>> [2/2] Local DNS: dnsmasq -> http://onemarketstartup.com/ on the LAN\n'
bash "$DNS" || printf '!! DNS setup did not complete — the site still works by IP (http://<server-ip>/).\n'

LAN_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
printf '\n====================================\n'
printf ' Install complete.\n'
printf '====================================\n'
cat <<EOF
  Website : http://${LAN_IP:-<server-ip>}/   (or http://onemarketstartup.com/ after the router DNS step below)
  API     : http://${LAN_IP:-<server-ip>}/api/products
  Logins  : admin/admin123   sam/password   priya/priya123

  The API runs as a systemd service (onemarketstartup-api) and auto-starts on boot.
  To start it in the foreground instead:
      sudo systemctl stop onemarketstartup-api && sudo bash start.sh

  ONE step left so http://onemarketstartup.com/ works from OTHER devices:
      set your router's DHCP DNS server to ${LAN_IP:-<server-ip>}
      then renew DHCP on each device (toggle Wi-Fi / ipconfig /renew).
EOF