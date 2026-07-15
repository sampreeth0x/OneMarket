#!/usr/bin/env bash
# =============================================================================
# OneMarketStartup — Ubuntu deployment (LAN-only).
#
# Installs Apache + PHP + MySQL + Node, imports the schema, creates a dedicated
# DB user, configures the Apache reverse-proxy vhost, and registers the Node API
# as a systemd service. Opens port 80 only to private/LAN ranges (never public).
#
# Run on the Ubuntu host with sudo:
#     sudo bash deploy/ubuntu-setup.sh
#
# Re-runnable: skips the schema import if the `products` table already exists,
# and reuses the DB password saved at /etc/onemarketstartup/db.pass.
# =============================================================================
set -euo pipefail

DB_NAME="shop"
DB_USER="onemarketstartup"
WEB_DIR="/var/www/html/onemarketstartup"
APP_DIR="/opt/onemarketstartup"
PASS_FILE="/etc/onemarketstartup/db.pass"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"

[[ $EUID -eq 0 ]] || { echo "Run with sudo:  sudo bash deploy/ubuntu-setup.sh"; exit 1; }
[[ -f "$REPO_DIR/schema.sql" && -d "$REPO_DIR/web" && -d "$REPO_DIR/node-api" ]] \
  || { echo "Could not find repo files next to this script ($REPO_DIR). Run from inside the repo."; exit 1; }

# ---- DB password: reuse if present, else generate + persist (root-readable) ----
if [[ -f "$PASS_FILE" ]]; then
  DB_PASS="$(cat "$PASS_FILE")"
else
  DB_PASS="$(openssl rand -base64 24 | tr -d '/+=' | cut -c1-24)"
  install -d -m 0750 /etc/onemarketstartup
  printf '%s' "$DB_PASS" > "$PASS_FILE"; chmod 600 "$PASS_FILE"
fi
echo ">> DB password for '$DB_USER' saved at $PASS_FILE"

# ---- Packages ----
echo ">> Installing packages (apache2, php, mysql, nodejs)..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y apache2 libapache2-mod-php php php-mysql mysql-server nodejs npm openssl curl ufw

# ---- MySQL ----
echo ">> Starting MySQL..."
systemctl enable --now mysql 2>/dev/null || systemctl enable --now mysqld

echo ">> Importing schema (if first run)..."
if [[ "$(mysql -N -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$DB_NAME' AND table_name='products'")" -eq 0 ]]; then
  mysql < "$REPO_DIR/schema.sql"
  echo "   schema.sql imported."
else
  echo "   schema already present — skipping (to reset: sudo mysql -e 'DROP DATABASE shop' and rerun)."
fi

echo ">> Creating DB user '$DB_USER' (socket + 127.0.0.1)..."
mysql <<SQL
CREATE USER IF NOT EXISTS '$DB_USER'@'localhost'   IDENTIFIED BY '$DB_PASS';
CREATE USER IF NOT EXISTS '$DB_USER'@'127.0.0.1'   IDENTIFIED BY '$DB_PASS';
ALTER USER '$DB_USER'@'localhost' IDENTIFIED BY '$DB_PASS';
ALTER USER '$DB_USER'@'127.0.0.1' IDENTIFIED BY '$DB_PASS';
GRANT ALL PRIVILEGES ON $DB_NAME.* TO '$DB_USER'@'localhost';
GRANT ALL PRIVILEGES ON $DB_NAME.* TO '$DB_USER'@'127.0.0.1';
FLUSH PRIVILEGES;
SQL

# ---- Web files ----
echo ">> Copying web/ -> $WEB_DIR..."
install -d -m 0755 "$WEB_DIR"
cp -a "$REPO_DIR/web/." "$WEB_DIR/"
install -d -m 0777 "$WEB_DIR/uploads"   # intentionally writable + executable (the upload vuln)
chown -R www-data:www-data "$WEB_DIR"

# ---- Node API ----
echo ">> Copying node-api -> $APP_DIR and installing deps..."
install -d -m 0755 "$APP_DIR"
rm -rf "$APP_DIR/node-api"
cp -a "$REPO_DIR/node-api" "$APP_DIR/"
cd "$APP_DIR/node-api" && npm install --omit=dev
chown -R www-data:www-data "$APP_DIR"

# ---- systemd ----
echo ">> Installing systemd unit..."
cp "$SCRIPT_DIR/onemarketstartup-api.service" /etc/systemd/system/onemarketstartup-api.service
sed -i "s/CHANGEME_DB_PASS/$DB_PASS/" /etc/systemd/system/onemarketstartup-api.service
systemctl daemon-reload
systemctl enable --now onemarketstartup-api

# ---- Apache ----
echo ">> Configuring Apache vhost..."
cp "$SCRIPT_DIR/onemarketstartup.conf" /etc/apache2/sites-available/onemarketstartup.conf
sed -i "s/CHANGEME_DB_PASS/$DB_PASS/" /etc/apache2/sites-available/onemarketstartup.conf
a2enmod proxy proxy_http >/dev/null
a2dissite 000-default >/dev/null 2>&1 || true
a2ensite onemarketstartup >/dev/null
apache2ctl configtest
systemctl reload apache2

# ---- Firewall: LAN only ----
echo ">> Firewall (LAN-only: SSH + HTTP from private ranges)..."
ufw allow OpenSSH
ufw allow from 10.0.0.0/8      to any port 80 proto tcp
ufw allow from 172.16.0.0/12   to any port 80 proto tcp
ufw allow from 192.168.0.0/16  to any port 80 proto tcp
ufw --force enable

# ---- Done ----
LAN_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
echo
echo "============================================================"
echo "  OneMarketStartup deployed. Open from another machine on your LAN:"
echo "    http://${LAN_IP:-<server-LAN-ip>}/"
echo "  Or by name (set up LAN DNS: sudo bash deploy/ubuntu-dns.sh):"
echo "    http://onemarketstartup.com/   (also http://onemarketstartup/  and  http://onemarketstartup.local/)"
echo "  Node API (proxied, same origin):"
echo "    http://${LAN_IP:-<server-LAN-ip>}/api/products"
echo "  Lab logins:  admin/admin123   sam/password   priya/priya123"
echo "  DB password: sudo cat $PASS_FILE"
echo
echo "  Services:  systemctl status onemarketstartup-api apache2 mysql"
echo "  Logs:      journalctl -u onemarketstartup-api -f   |   tail -f /var/log/apache2/onemarketstartup-error.log"
echo "============================================================"