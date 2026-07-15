#!/usr/bin/env bash
# =============================================================================
# OneMarketStartup start.sh — production-ready launcher for the Ubuntu deployment.
#
# Brings up MySQL + Apache, loads database credentials through a safe fallback
# chain, ensures Node dependencies are installed, and starts the Node shop API
# in the FOREGROUND (Ctrl-C to stop). Apache serves the PHP frontend + static
# site and reverse-proxies /api -> http://127.0.0.1:3000/api.
#
# Credential precedence (highest -> lowest):
#   1. Exported environment variables (DB_HOST, DB_USER, DB_PASS, DB_NAME)
#   2. /etc/onemarketstartup/db.pass          (password only; written by deploy script)
#   3. Config file                   (.env-style: $ONEMARKETSTARTUP_ENV, $REPO/.env,
#                                     /etc/onemarketstartup/onemarketstartup.env)
#   4. Safe defaults                 (host/db/user only — never a password)
#
#   Existing environment variables are NEVER overwritten.
#
# Usage:
#   sudo bash start.sh          # recommended (services + protected cred file)
#   bash start.sh               # if passwordless sudo is configured
#   sudo bash start.sh install  # one-shot full install (packages+DB+Apache+DNS)
#   sudo bash start.sh deploy   # sync web/ + node-api/ to the server & restart API
#   sudo bash start.sh dns      # set up dnsmasq so http://onemarketstartup.com/ resolves on the LAN
#   bash start.sh --help        # show this help
#
# Compatible with: Ubuntu 22.04+, MySQL 8, Apache2, Node.js 16+.
# =============================================================================
set -Eeuo pipefail

# -----------------------------------------------------------------------------
# Paths / constants
# -----------------------------------------------------------------------------
readonly PASS_FILE="/etc/onemarketstartup/db.pass"
readonly APP_DIR="node-api"
readonly API_PORT=3000
readonly DB_DEFAULT_HOST="127.0.0.1"
readonly DB_DEFAULT_NAME="shop"
readonly DB_DEFAULT_USER="onemarketstartup"
# Server install locations (must match deploy/ubuntu-setup.sh).
readonly WEB_DIR="/var/www/html/onemarketstartup"
readonly NODE_DEPLOY_DIR="/opt/onemarketstartup/node-api"

# Resolve the repo root from this script's own location (follows symlinks,
# works from any cwd). Computed before anything else so CONFIG_FILES is correct.
REPO="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
readonly REPO

# Optional .env-style config files (empty entries are ignored at load time).
CONFIG_FILES=("${ONEMARKETSTARTUP_ENV:-}" "${REPO}/.env" "/etc/onemarketstartup/onemarketstartup.env")
readonly CONFIG_FILES

# -----------------------------------------------------------------------------
# Globals (credential vars are intentionally NOT initialized here so that values
# exported in the environment are preserved; they are read via ${VAR:-}.)
# -----------------------------------------------------------------------------
CRED_SOURCE=""
LAN_IP=""

# -----------------------------------------------------------------------------
# Logging (colour only on a TTY, so logs stay grep-friendly when piped)
# -----------------------------------------------------------------------------
if [[ -t 1 ]]; then
  C_G=$'\033[1;32m'; C_Y=$'\033[1;33m'; C_R=$'\033[1;31m'
  C_B=$'\033[1;34m'; C_D=$'\033[2m'; C_N=$'\033[0m'
else
  C_G=''; C_Y=''; C_R=''; C_B=''; C_D=''; C_N=''
fi
readonly C_G C_Y C_R C_B C_D C_N

log_ok()   { printf '%s\xe2\x9c\x93%s %s\n' "$C_G" "$C_N" "$*"; }   # ✓
log_info() { printf '%s\xe2\x86\x92%s %s\n' "$C_B" "$C_N" "$*"; }   # →
log_warn() { printf '%s!%s %s\n'                "$C_Y" "$C_N" "$*" >&2; }
log_err()  { printf '%s\xe2\x9c\x97%s %s\n' "$C_R" "$C_N" "$*" >&2; }   # ✗
section()  { printf '\n'; }

banner() {
  printf '%s====================================%s\n' "$C_B" "$C_N"
  printf ' OneMarketStartup Startup\n'
  printf '%s====================================%s\n' "$C_B" "$C_N"
}
footer() { printf '%s====================================%s\n' "$C_B" "$C_N"; }

# Fail loudly but with context. set -E lets this fire inside functions/subshells;
# commands tested in a conditional (if/||) are exempt, so expected non-zeros are quiet.
trap 'log_err "unexpected failure (exit code $?)"; exit 1' ERR

# -----------------------------------------------------------------------------
# Privilege handling: prepend sudo only when not already root and sudo exists.
# Stored as an array so expansion is word-split-safe.
# -----------------------------------------------------------------------------
if [[ ${EUID} -eq 0 ]]; then
  SUDO=()
elif command -v sudo >/dev/null 2>&1; then
  SUDO=(sudo)
else
  SUDO=()
fi

# -----------------------------------------------------------------------------
# Small utilities
# -----------------------------------------------------------------------------

# Strip CR/LF (password files written by printf may or may not end in a newline).
_trim() {
  local v="$1"
  v="${v//$'\r'/}"
  v="${v//$'\n'/}"
  printf '%s' "$v"
}

# Return 0 if something is listening on localhost:$1 (bash /dev/tcp, no deps).
port_open() {
  local port="$1"
  : >"/dev/tcp/127.0.0.1/${port}" 2>/dev/null
}

# Hard-fail if a required command is missing.
require_cmd() {
  local cmd="$1" hint="$2"
  command -v "$cmd" >/dev/null 2>&1 || { log_err "$cmd not found — $hint"; exit 1; }
}

# Ensure a systemd service is active. Accepts fallback unit names (mysql/mysqld).
ensure_service() {
  local label="$1"; shift
  local svc
  if ! command -v systemctl >/dev/null 2>&1; then
    log_warn "systemctl unavailable — cannot manage $label; start it manually if needed"
    return 1
  fi
  for svc in "$@"; do
    if systemctl is-active --quiet "$svc" 2>/dev/null; then
      log_ok "$label running"
      return 0
    fi
  done
  log_info "starting $label..."
  for svc in "$@"; do
    if "${SUDO[@]}" systemctl start "$svc" 2>/dev/null; then
      sleep 1
      if systemctl is-active --quiet "$svc" 2>/dev/null; then
        log_ok "$label running"
        return 0
      fi
    fi
  done
  log_err "$label is not running"
  log_warn "  start manually: ${SUDO[*]:+sudo }systemctl start $1"
  return 1
}

# -----------------------------------------------------------------------------
# Credential loading
# -----------------------------------------------------------------------------

# Set host/db/user defaults ONLY where unset (never clobber env or prior values).
_apply_db_defaults() {
  : "${DB_HOST:=$DB_DEFAULT_HOST}"
  : "${DB_NAME:=$DB_DEFAULT_NAME}"
  : "${DB_USER:=$DB_DEFAULT_USER}"
}

# Print a specific, actionable diagnostic when the password file is unreachable
# because its directory is not traversable (the classic 0750 problem).
_diag_pass_permissions() {
  local dir perm
  dir="$(dirname "$PASS_FILE")"
  perm="$(stat -c '%A %U:%G' "$dir" 2>/dev/null || echo '?')"
  cat >&2 <<EOF

${C_Y}!${C_N} ${PASS_FILE} exists but is not readable by the current user ($(id -un)).
    Directory permissions: ${perm}
    The directory is not traversable by this user, so the file cannot be reached.

    Suggested fix:
      sudo chmod 755 ${dir}
      sudo chmod 600 ${PASS_FILE}
EOF
}

# Load the password from /etc/onemarketstartup/db.pass. Handles root, sudo, and the
# permission-blocked cases. Returns 0 on success, 1 otherwise.
_load_pass_file() {
  local raw dir

  # Readable by us directly?
  if [[ -r "$PASS_FILE" ]]; then
    raw="$(cat "$PASS_FILE" 2>/dev/null || true)"
    DB_PASS="$(_trim "$raw")"
    [[ -n "$DB_PASS" ]] && return 0
    log_warn "$PASS_FILE is empty"
    return 1
  fi

  dir="$(dirname "$PASS_FILE")"
  # Directory exists but we can't traverse it (e.g. 0750) -> diagnose even
  # before attempting sudo, so the user understands the real cause.
  if [[ -d "$dir" && ! -x "$dir" ]]; then
    _diag_pass_permissions
  fi

  # Not readable by us, but root can see it — try via sudo (works on Ubuntu
  # where the deploy wrote the file root-owned at 0600).
  if [[ ${EUID} -ne 0 && ${#SUDO[@]} -gt 0 ]] && "${SUDO[@]}" test -e "$PASS_FILE" 2>/dev/null; then
    if raw="$("${SUDO[@]}" cat "$PASS_FILE" 2>/dev/null)"; then
      DB_PASS="$(_trim "$raw")"
      [[ -n "$DB_PASS" ]] && return 0
    fi
    log_err "could not read $PASS_FILE with sudo"
  fi
  return 1
}

# Parse a .env-style file (KEY=VALUE) for DB_HOST/DB_USER/DB_PASS/DB_NAME only.
# Does NOT execute shell code. Never overwrites a value already in the environment.
_parse_env_file() {
  local f="$1" line key val
  [[ -r "$f" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"                          # drop comments
    line="${line#"${line%%[![:space:]]*}"}"      # left-trim
    line="${line%"${line##*[![:space:]]}"}"      # right-trim
    [[ -z "$line" ]] && continue
    # shellcheck disable=SC2312  (regex on a controlled, trimmed line)
    [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
    key="${BASH_REMATCH[1]}"
    case "$key" in
      DB_HOST|DB_USER|DB_PASS|DB_NAME) ;;
      *) continue ;;
    esac
    val="${BASH_REMATCH[2]}"
    val="${val#"${val%%[![:space:]]*}"}"          # left-trim value
    val="${val%"${val##*[![:space:]]}"}"          # right-trim value
    case "$val" in                               # strip one pair of quotes
      \"*\") val="${val#\"}"; val="${val%\"}" ;;
      \'*\") val="${val#\'}"; val="${val%\'}" ;;
    esac
    # Never overwrite a value already defined in the environment.
    if [[ -z "${!key+x}" ]]; then export "$key=$val"; fi
  done < "$f"
  return 0
}

# Master credential loader. On success: DB_HOST/DB_USER/DB_NAME/DB_PASS are set,
# CRED_SOURCE names the origin, returns 0. On failure: prints guidance, returns 1.
load_db_credentials() {
  local cfg

  # 1. Environment variables (highest priority).
  if [[ -n "${DB_PASS:-}" ]]; then
    CRED_SOURCE="environment variables"
    _apply_db_defaults
    return 0
  fi

  # 2. /etc/onemarketstartup/db.pass.
  if _load_pass_file; then
    CRED_SOURCE="$PASS_FILE"
    _apply_db_defaults
    return 0
  fi

  # 3. Config file(s).
  for cfg in "${CONFIG_FILES[@]}"; do
    [[ -z "$cfg" ]] && continue
    if _parse_env_file "$cfg" && [[ -n "${DB_PASS:-}" ]]; then
      CRED_SOURCE="config: $cfg"
      _apply_db_defaults
      return 0
    fi
  done

  # 4. No credentials anywhere — fail with actionable guidance.
  _print_cred_failure
  return 1
}

_print_cred_failure() {
  local listed="" cfg
  for cfg in "${CONFIG_FILES[@]}"; do
    [[ -z "$cfg" ]] && continue
    listed+="${listed:+, }$cfg"
  done
  cat >&2 <<EOF

${C_R}ERROR:${C_N} unable to load database credentials.

Checked:
  - Environment variables (DB_PASS)
  - ${PASS_FILE}
  - Config files: ${listed:-none}

Suggestions:
  - Run the deploy:  sudo bash deploy/ubuntu-setup.sh
  - Provide credentials via environment:
      DB_HOST=127.0.0.1 DB_USER=onemarketstartup DB_NAME=shop DB_PASS=... bash start.sh
  - Or create a config file (KEY=VALUE): /etc/onemarketstartup/onemarketstartup.env
  - Verify permissions:  sudo chmod 755 /etc/onemarketstartup && sudo chmod 600 ${PASS_FILE}
EOF
}

# -----------------------------------------------------------------------------
# Install mode: one-shot full install. Delegates to install.sh at the repo root
# (which runs deploy/ubuntu-setup.sh + deploy/ubuntu-dns.sh). Equivalent to
# `sudo bash install.sh`. Must run as root.
# -----------------------------------------------------------------------------
cmd_install() {
  [[ ${EUID} -eq 0 ]] || { log_err "install must run as root — try: sudo bash start.sh install"; exit 1; }
  local inst="${REPO}/install.sh"
  [[ -f "$inst" ]] || { log_err "$inst not found (run from the repo root)"; exit 1; }
  bash "$inst"
  exit $?
}

# -----------------------------------------------------------------------------
# DB migration: bring the live schema up to date, idempotently. Runs as part of
# deploy so new columns exist before the new code starts — no manual SQL needed
# by the operator. Uses MYSQL_PWD (not -p) so the password never appears on the
# command line / process list and is never printed.
# -----------------------------------------------------------------------------
_run_db_migration() {
  load_db_credentials || { log_warn "DB credentials unavailable — schema migration skipped (run 'sudo bash start.sh install' first)"; return 0; }
  command -v mysql >/dev/null 2>&1 || { log_warn "mysql client not found — schema migration skipped"; return 0; }

  log_info "applying schema migration (idempotent) -> ${DB_NAME}"
  if MYSQL_PWD="${DB_PASS}" mysql -h"${DB_HOST:-127.0.0.1}" -u"${DB_USER}" "${DB_NAME}" 2>&1 <<'SQL'
-- Add full_name if the column is missing (guarded via information_schema; works
-- on MySQL 5.7+/8.0 and MariaDB, which do not all support ADD COLUMN IF NOT EXISTS).
SET @s := (SELECT IF(
  (SELECT COUNT(*) FROM information_schema.COLUMNS
     WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'users' AND COLUMN_NAME = 'full_name') > 0,
  'SELECT 1',
  'ALTER TABLE users ADD COLUMN full_name VARCHAR(100) AFTER password'));
PREPARE stmt FROM @s; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @s := (SELECT IF(
  (SELECT COUNT(*) FROM information_schema.COLUMNS
     WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'users' AND COLUMN_NAME = 'phone') > 0,
  'SELECT 1',
  'ALTER TABLE users ADD COLUMN phone VARCHAR(20) AFTER email'));
PREPARE stmt FROM @s; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- Seed PII for the built-in demo accounts only where it is still blank, so the
-- hidden /staff/ admin panel has realistic data to leak on day one.
UPDATE users SET full_name='Site Administrator', phone='+91-9800000001' WHERE username='admin' AND (full_name IS NULL OR full_name='');
UPDATE users SET full_name='Sam Anderson',       phone='+91-9800000002' WHERE username='sam'    AND (full_name IS NULL OR full_name='');
UPDATE users SET full_name='Priya Sharma',       phone='+91-9800000003' WHERE username='priya'  AND (full_name IS NULL OR full_name='');
UPDATE users SET full_name='Guest User',         phone='+91-9800000000' WHERE username='guest'  AND (full_name IS NULL OR full_name='');
SQL
  then
    log_ok "schema migration applied (users.full_name + users.phone present; demo PII seeded)"
  else
    log_warn "schema migration reported an error — new sign-ups may fail until resolved"
    log_warn "  (run 'sudo bash start.sh install' to build a fresh database from schema.sql)"
  fi
}

# -----------------------------------------------------------------------------
# Deploy mode: sync local web/ + node-api/ to the server install locations and
# restart the onemarketstartup-api service. Must run as root (writes /var/www + /opt,
# calls systemctl). This is the quick way to push code changes (e.g. a new
# login.html / register endpoint) without re-running the full setup script.
# -----------------------------------------------------------------------------
cmd_deploy() {
  [[ ${EUID} -eq 0 ]] || { log_err "deploy must run as root — try: sudo bash start.sh deploy"; exit 1; }

  banner
  log_info "syncing local repo -> server install locations"

  [[ -d "${REPO}/web" ]]     || { log_err "${REPO}/web not found"; exit 1; }
  [[ -d "${REPO}/${APP_DIR}" ]] || { log_err "${REPO}/${APP_DIR} not found"; exit 1; }

  # 1. Copy web/ (HTML, CSS, JS, images, php) -> /var/www/html/onemarketstartup
  log_info "copying web/ -> ${WEB_DIR}"
  install -d -m 0755 "${WEB_DIR}"
  cp -a "${REPO}/web/." "${WEB_DIR}/"
  # uploads/ must stay writable + executable (the insecure-upload lab vuln).
  install -d -m 0777 "${WEB_DIR}/uploads"

  # 2. Copy node-api/ -> /opt/onemarketstartup/node-api
  log_info "copying ${APP_DIR}/ -> ${NODE_DEPLOY_DIR}"
  install -d -m 0755 "${NODE_DEPLOY_DIR}"
  rm -rf "${NODE_DEPLOY_DIR}"
  cp -a "${REPO}/${APP_DIR}" "${NODE_DEPLOY_DIR}"

  # 3. Ownership: Apache/Node run as www-data.
  chown -R www-data:www-data "${WEB_DIR}" "${NODE_DEPLOY_DIR}"

  # 4. Ensure Node dependencies are present in the deployed copy.
  if [[ ! -d "${NODE_DEPLOY_DIR}/node_modules" ]]; then
    require_cmd npm "install Node.js 16+ (https://nodejs.org)"
    log_info "installing Node dependencies in ${NODE_DEPLOY_DIR}"
    ( cd "${NODE_DEPLOY_DIR}" && npm install --omit=dev ) || { log_err "npm install failed"; exit 1; }
    chown -R www-data:www-data "${NODE_DEPLOY_DIR}"
  fi

  # 5. Migrate the live DB schema (idempotent) so the new code's columns exist.
  _run_db_migration

  # 6. Restart the API so the new code is live.
  if command -v systemctl >/dev/null 2>&1; then
    log_info "restarting onemarketstartup-api"
    systemctl daemon-reload
    systemctl restart onemarketstartup-api
    sleep 1
    if systemctl is-active --quiet onemarketstartup-api; then
      log_ok "onemarketstartup-api running"
    else
      log_err "onemarketstartup-api failed to start"
      log_warn "  logs: journalctl -u onemarketstartup-api -n 40 --no-pager"
      systemctl status onemarketstartup-api --no-pager || true
      exit 1
    fi
  else
    log_warn "systemctl unavailable — restart the API manually"
  fi

  section
  log_ok "deploy complete"
  LAN_IP="$(hostname -I 2>/dev/null | awk '{print $1}')" || LAN_IP=""
  _print_urls
  footer
}

# -----------------------------------------------------------------------------
# DNS mode: set up dnsmasq so the LAN can resolve `onemarketstartup.com` (a PRIVATE
# lab name, not the public internet domain) -> this server. Delegates to
# deploy/ubuntu-dns.sh, which handles the Ubuntu 22.04 systemd-resolved/port-53
# wrinkle and prints the router step. Must run as root (installs packages,
# reconfigures DNS, edits firewall).
# -----------------------------------------------------------------------------
cmd_dns() {
  [[ ${EUID} -eq 0 ]] || { log_err "dns must run as root — try: sudo bash start.sh dns"; exit 1; }
  local script="${REPO}/deploy/ubuntu-dns.sh"
  [[ -f "$script" ]] || { log_err "$script not found (run from the repo root)"; exit 1; }
  banner
  log_info "setting up local DNS (dnsmasq) — delegates to deploy/ubuntu-dns.sh"
  bash "$script"
}

# -----------------------------------------------------------------------------
# Node dependencies
# -----------------------------------------------------------------------------
ensure_node_deps() {
  if [[ -d "${REPO}/${APP_DIR}/node_modules" ]]; then
    log_ok "Node dependencies present"
    return 0
  fi
  require_cmd npm "install Node.js 16+ (https://nodejs.org)"
  log_info "installing Node dependencies (first run)..."
  if ( cd "${REPO}/${APP_DIR}" && npm install --omit=dev ); then
    log_ok "Node dependencies installed"
    return 0
  fi
  log_err "npm install failed"
  return 1
}

# -----------------------------------------------------------------------------
# Output helpers
# -----------------------------------------------------------------------------
_print_urls() {
  printf '\nAPI:\n  http://127.0.0.1:%s/api\n' "$API_PORT"
  printf '\nWebsite:\n  http://%s/    (after: sudo bash start.sh dns)\n' "${LAN_IP:-localhost}"
  printf '          http://onemarketstartup.com/   (LAN-only name, once DNS is set up)\n'
}

_usage() {
  sed -n '2,/^# =====/{ /^# =====/q; s/^# \?//p }' "${BASH_SOURCE[0]}" 2>/dev/null \
    || grep '^#' "${BASH_SOURCE[0]}"
}

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------
main() {
  case "${1:-}" in
    install) cmd_install; exit 0 ;;
    deploy)  cmd_deploy;  exit 0 ;;
    dns)     cmd_dns;     exit 0 ;;
    --help|-h) _usage; exit 0 ;;
  esac

  banner
  require_cmd node "install Node.js 16+ (https://nodejs.org)"

  if [[ ! -d "${REPO}/${APP_DIR}" ]]; then
    log_err "${APP_DIR}/ not found next to start.sh — run from the repo root"
    exit 1
  fi

  section
  ensure_service "MySQL"  mysql  mysqld || true
  ensure_service "Apache" apache2 httpd  || true

  section
  if load_db_credentials; then
    log_ok "Database credentials loaded (source: ${CRED_SOURCE})"
    printf '    %sHost%s : %s\n' "$C_D" "$C_N" "${DB_HOST:-}"
    printf '    %sUser%s : %s\n' "$C_D" "$C_N" "${DB_USER:-}"
    printf '    %sDB  %s : %s\n' "$C_D" "$C_N" "${DB_NAME:-}"
  else
    exit 1
  fi

  section
  ensure_node_deps || exit 1

  # Hand the credentials to the Node process.
  export DB_HOST DB_USER DB_PASS DB_NAME

  # Best-effort LAN IP for the printed URL.
  LAN_IP="$(hostname -I 2>/dev/null | awk '{print $1}')" || LAN_IP=""
  [[ -z "$LAN_IP" ]] && LAN_IP="localhost"

  section
  if port_open "$API_PORT"; then
    log_ok "Node API already running on :${API_PORT}"
    _print_urls
    printf '\n  (to run it manually, stop the service first: %ssystemctl stop onemarketstartup-api)\n' \
      "${SUDO[*]:+sudo }"
    footer
    exit 0
  fi

  log_info "Starting Node API..."
  _print_urls
  footer
  cd "${REPO}/${APP_DIR}"
  exec node app.js
}

main "$@"