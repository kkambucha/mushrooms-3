#!/usr/bin/env bash
# Locate geoip.dat inside 3x-ui v3.8.5 and install the Moscow cron.

geoip_discover_container_path() {
  local found
  found="$(docker exec mushrooms_3xui sh -c 'find /usr /app /etc -name geoip.dat 2>/dev/null | head -n1' || true)"
  if [[ -z "$found" ]]; then
    found="/usr/local/x-ui/bin/geoip.dat"
    warn "geoip.dat not found in container — using ${found}"
  else
    log "geoip.dat in container: ${found}"
  fi
  printf '%s\n' "$found" >"${DEPLOY_DIR}/geoip.container-path"
  chmod 644 "${DEPLOY_DIR}/geoip.container-path"
}

install_geoip_updater() {
  log "Installing geoip updater (Mon/Wed/Sun 04:00 Europe/Moscow)"
  mkdir -p "${DEPLOY_DIR}/bin" "${DEPLOY_DIR}/data/geo"
  cp "${REPO_DIR}/bin/update-geoip.sh" "${DEPLOY_DIR}/bin/update-geoip.sh"
  chmod 755 "${DEPLOY_DIR}/bin/update-geoip.sh"
  geoip_discover_container_path
  install_geoip_logrotate
  cat >/etc/cron.d/mushrooms-geoip <<EOF
CRON_TZ=Europe/Moscow
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
0 4 * * 1,3,0 root ${DEPLOY_DIR}/bin/update-geoip.sh
EOF
  chmod 644 /etc/cron.d/mushrooms-geoip
  if ! "${DEPLOY_DIR}/bin/update-geoip.sh"; then
    warn "Initial geoip download failed — image defaults stay until the next cron run"
  fi
}
