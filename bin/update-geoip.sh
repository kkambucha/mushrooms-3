#!/usr/bin/env bash
# Refresh geoip.dat + geosite.dat for the 3x-ui container.
# One pair of files on disk. Partials are removed on exit. No .bak history.
set -euo pipefail

DEPLOY_DIR="${DEPLOY_DIR:-/opt/mushrooms}"
GEO_DIR="${DEPLOY_DIR}/data/geo"
LOG="/var/log/mushrooms-geoip.log"
PATH_FILE="${DEPLOY_DIR}/geoip.container-path"
PANEL_URL="${PANEL_URL:-http://127.0.0.1:2053}"
GEOIP_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"
GEOSITE_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
MIN_BYTES=1000000

mkdir -p "$GEO_DIR"
touch "$LOG"

_log() { printf '%s %s\n' "$(date -Is)" "$*" | tee -a "$LOG"; }

_cleanup() {
  rm -f "${GEO_DIR}/"*.partial
}
trap _cleanup EXIT

_stage() {
  local url="$1" tmp="$2" n
  rm -f "$tmp"
  curl -fL --retry 2 --retry-max-time 60 --connect-timeout 15 --max-time 180 \
    -o "$tmp" "$url"
  n="$(wc -c <"$tmp" | tr -d ' ')"
  if [[ "$n" -lt "$MIN_BYTES" ]]; then
    _log "ERROR: ${url} too small (${n} bytes) — keeping previous files"
    return 1
  fi
}

_panel_restart_xray() {
  local user pass jar token body code
  user="$(sed -n 's/^  Username:[[:space:]]*//p' "${DEPLOY_DIR}/DEPLOY.txt" | head -n1)"
  pass="$(sed -n 's/^  Password:[[:space:]]*//p' "${DEPLOY_DIR}/DEPLOY.txt" | head -n1)"
  [[ -n "$user" && -n "$pass" ]] || return 1
  jar="$(mktemp)"
  token="$(curl -sS -c "$jar" -b "$jar" -H 'Accept: application/json' "${PANEL_URL}/csrf-token" \
    | jq -r '.obj // empty')"
  [[ -n "$token" ]] || { rm -f "$jar"; return 1; }
  body="$(jq -nc --arg u "$user" --arg p "$pass" '{username:$u,password:$p}')"
  code="$(curl -sS -o /dev/null -w '%{http_code}' -c "$jar" -b "$jar" \
    -H 'Content-Type: application/json' -H "X-CSRF-Token: ${token}" \
    -d "$body" "${PANEL_URL}/login" || true)"
  [[ "$code" == "200" ]] || { rm -f "$jar"; return 1; }
  token="$(curl -sS -c "$jar" -b "$jar" -H 'Accept: application/json' "${PANEL_URL}/csrf-token" \
    | jq -r '.obj // empty')"
  curl -sS -c "$jar" -b "$jar" -H 'Content-Type: application/json' -H "X-CSRF-Token: ${token}" \
    -d '{}' "${PANEL_URL}/panel/api/server/restartXrayService" >/dev/null
  rm -f "$jar"
}

_copy_into_container() {
  local geoip_path dir
  [[ -f "$PATH_FILE" ]] || { _log "ERROR: missing ${PATH_FILE}"; return 1; }
  geoip_path="$(tr -d '[:space:]' <"$PATH_FILE")"
  dir="$(dirname "$geoip_path")"
  docker cp "${GEO_DIR}/geoip.dat" "mushrooms_3xui:${dir}/geoip.dat"
  docker cp "${GEO_DIR}/geosite.dat" "mushrooms_3xui:${dir}/geosite.dat"
}

# Drop leftover partials from a killed run before downloading.
rm -f "${GEO_DIR}/"*.partial

if [[ "${1:-}" == "restore" ]]; then
  [[ -s "${GEO_DIR}/geoip.dat" && -s "${GEO_DIR}/geosite.dat" ]] || {
    _log "restore: no host dat yet"
    exit 0
  }
  _copy_into_container
  _panel_restart_xray || _log "WARN: Xray API restart failed after restore"
  _log "restored geoip/geosite into container"
  exit 0
fi

_log "download start"
_stage "$GEOIP_URL" "${GEO_DIR}/geoip.dat.partial"
_stage "$GEOSITE_URL" "${GEO_DIR}/geosite.dat.partial"
mv -f "${GEO_DIR}/geoip.dat.partial" "${GEO_DIR}/geoip.dat"
mv -f "${GEO_DIR}/geosite.dat.partial" "${GEO_DIR}/geosite.dat"
_copy_into_container
if _panel_restart_xray; then
  _log "updated geoip+geosite and restarted Xray"
else
  _log "WARN: files copied but Xray API restart failed"
  exit 1
fi
