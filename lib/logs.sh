#!/usr/bin/env bash
# Host logrotate for files that are not Docker json logs.

install_geoip_logrotate() {
  cat >/etc/logrotate.d/mushrooms-geoip <<'EOF'
/var/log/mushrooms-geoip.log {
  weekly
  rotate 4
  compress
  missingok
  notifempty
  copytruncate
}
EOF
}
