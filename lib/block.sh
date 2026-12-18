#!/usr/bin/env bash
# Idempotent RF drop rules inside the 3x-ui Xray template.
# DNS block is left untouched. Matched RU names and geoip:ru go to blackhole.
# domainStrategy IPIfNonMatch: if no name rule matches, resolve the domain and check geoip:ru.

block_merge_template() {
  local tpl="$1" dns_before dns_after merged
  dns_before="$(echo "$tpl" | jq -c '.dns // null')"
  merged="$(echo "$tpl" | jq -c '
    .outbounds = (
      if ([.outbounds[]?.tag] | index("blocked") != null) then
        .outbounds
      else
        (.outbounds // []) + [{protocol: "blackhole", tag: "blocked"}]
      end
    )
    | .routing = (.routing // {rules: []})
    | .routing.domainStrategy = "IPIfNonMatch"
    | .routing.rules = (
        [(.routing.rules // [])[] | select((.ruleTag // "") | startswith("mushrooms-ru-block") | not)]
        + [
          {type: "field", ruleTag: "mushrooms-ru-block-names", outboundTag: "blocked", domain: ["geosite:category-ru", "domain:ru", "domain:su", "domain:xn--p1ai"]},
          {type: "field", ruleTag: "mushrooms-ru-block-ip", outboundTag: "blocked", ip: ["geoip:ru"]}
        ]
      )
    ')"
  dns_after="$(echo "$merged" | jq -c '.dns // null')"
  [[ "$dns_before" == "$dns_after" ]] || die "dns block changed during block merge — aborting"
  echo "$merged" | jq -e '
    ([.routing.rules[]?.ruleTag] | index("mushrooms-ru-block-names") != null)
    and ([.routing.rules[]?.ruleTag] | index("mushrooms-ru-block-ip") != null)
  ' >/dev/null || die "RU block rules missing after merge"
  echo "$merged" | jq -e '[.outbounds[].tag] | index("blocked") != null' >/dev/null \
    || die "blocked outbound missing"
  echo "$merged" | jq -e '.outbounds[] | select(.tag == "blocked") | .protocol == "blackhole"' >/dev/null \
    || die "blocked outbound is not blackhole"
  echo "$merged" | jq -e '.routing.domainStrategy == "IPIfNonMatch"' >/dev/null \
    || die "routing domainStrategy is not IPIfNonMatch"
  printf '%s' "$merged"
}

block_apply() {
  log "Applying RF drop rules (names and geoip:ru -> blackhole)"
  local tpl new_tpl
  tpl="$(panel_xray_template_get)" || die "Cannot read Xray template from panel — RF drop not applied"
  new_tpl="$(block_merge_template "$tpl")"
  panel_xray_template_set "$new_tpl" || die "Cannot save Xray template with RF drop rules"
  panel_restart_xray || die "Xray restart failed after RF drop apply"
  sleep 2
  log "RF drop saved (dns unchanged; IPIfNonMatch; RU names and geoip:ru -> blocked; rest -> direct)"
}

# Load admin user/pass written by write_summary (DEPLOY.txt).
block_load_panel_creds_from_deploy() {
  local f="${DEPLOY_DIR}/DEPLOY.txt"
  [[ -f "$f" ]] || die "No ${f} — cannot reapply RF drop"
  ADMIN_USER="$(sed -n 's/^  Username:[[:space:]]*//p' "$f" | head -n1)"
  ADMIN_PASS="$(sed -n 's/^  Password:[[:space:]]*//p' "$f" | head -n1)"
  [[ -n "$ADMIN_USER" && -n "$ADMIN_PASS" ]] || die "Panel credentials not found in ${f}"
}

reapply_block_main() {
  log "Reapply RF drop only (no reinstall)"
  [[ -f "${DEPLOY_DIR}/docker-compose.yml" ]] || die "No install at ${DEPLOY_DIR}"
  block_load_panel_creds_from_deploy
  panel_init_cookie
  trap panel_cleanup_cookie EXIT
  panel_login "$ADMIN_USER" "$ADMIN_PASS"
  block_apply
  log "RF drop reapplied"
}
