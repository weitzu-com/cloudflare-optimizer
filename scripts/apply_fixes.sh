#!/bin/bash
# Cloudflare P0/P1 修复执行脚本
# 用法: ./apply_fixes.sh <ZONE_ID> <API_TOKEN> <priority> [dry-run]
# priority: p0 | p1 | all

ZONE="$1"
TOKEN="$2"
PRIORITY="${3:-all}"
DRY="${4:-false}"
API="https://api.cloudflare.com/client/v4/zones"

run() {
  local desc="$1"; shift
  echo ">>> $desc"
  if [ "$DRY" = "true" ]; then
    echo "    [DRY-RUN] $*"
  else
    eval "$*" | jq '{success, value: .result.value // .result.status // "check output"}'
  fi
}

# ===== P0 防线层 =====
apply_p0() {
  # 1. TLS Min → 1.2
  run "TLS 最低版本 → 1.2" \
    "curl -s -X PATCH '$API/$ZONE/settings/min_tls_version' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"value\": \"1.2\"}'"

  # 2. HSTS 启用
  run "HSTS 启用 (6月/子域/nosniff)" \
    "curl -s -X PATCH '$API/$ZONE/settings/security_header' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"value\": {\"strict_transport_security\": {\"enabled\": true, \"max_age\": 15552000, \"include_subdomains\": true, \"preload\": false, \"nosniff\": true}}}'"

  # 3. Security Level → high
  run "Security Level → high" \
    "curl -s -X PATCH '$API/$ZONE/settings/security_level' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"value\": \"high\"}'"

  # 4. Rocket Loader
  run "Rocket Loader → on" \
    "curl -s -X PATCH '$API/$ZONE/settings/rocket_loader' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"value\": \"on\"}'"

  # 5. Early Hints
  run "Early Hints → on" \
    "curl -s -X PATCH '$API/$ZONE/settings/early_hints' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"value\": \"on\"}'"

  # 6. Always Online
  run "Always Online → on" \
    "curl -s -X PATCH '$API/$ZONE/settings/always_online' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"value\": \"on\"}'"

  # 7. H2 Prioritization
  run "H2 Prioritization → on" \
    "curl -s -X PATCH '$API/$ZONE/settings/h2_prioritization' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"value\": \"on\"}'"

  # 8. Hotlink Protection
  run "Hotlink Protection → on" \
    "curl -s -X PATCH '$API/$ZONE/settings/hotlink_protection' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"value\": \"on\"}'"

  # 9. Auto Minify
  run "Auto Minify (CSS/HTML/JS)" \
    "curl -s -X PATCH '$API/$ZONE/settings/minify' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"value\": {\"css\": \"on\", \"html\": \"on\", \"js\": \"on\"}}'"
}

# ===== P1 加固层 =====
apply_p1() {
  # WAF Managed Rules (需要已知 ruleset IDs)
  run "WAF Managed Rules 部署" \
    "curl -s -X PUT '$API/$ZONE/rulesets/phases/http_request_firewall_managed/entrypoint' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"rules\":[{\"action\": \"execute\", \"action_parameters\": {\"id\": \"77454fe2d30c4220b5701f6fdfb893ba\", \"version\": \"latest\"}, \"expression\": \"true\", \"description\": \"Free Managed Ruleset\"}]}'"

  # WAF Custom Rules
  CUSTOM_RULESET=$(curl -s "$API/$ZONE/rulesets/phases/http_request_firewall_custom/entrypoint" -H "Authorization: Bearer $TOKEN" | jq -r '.result.id // empty')
  if [ -n "$CUSTOM_RULESET" ]; then
    run "WAF 自定义规则 6条" \
      "curl -s -X PUT '$API/$ZONE/rulesets/$CUSTOM_RULESET' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"rules\": [{\"action\": \"block\", \"expression\": \"(cf.threat_score ge 14)\", \"description\": \"Block high threat\"}, {\"action\": \"managed_challenge\", \"expression\": \"(cf.threat_score ge 5 and cf.threat_score lt 14)\", \"description\": \"Challenge medium threat\"}, {\"action\": \"block\", \"expression\": \"(http.request.uri.path contains \\\"../\\\")\", \"description\": \"Path traversal\"}, {\"action\": \"managed_challenge\", \"expression\": \"(http.request.uri.query contains \\\"<script>\\\" or http.request.uri.query contains \\\"union select\\\")\", \"description\": \"SQLi/XSS\"}, {\"action\": \"block\", \"expression\": \"(http.user_agent eq \\\"\\\" or http.user_agent contains \\\"sqlmap\\\" or http.user_agent contains \\\"nikto\\\")\", \"description\": \"Attack tool UAs\"}, {\"action\": \"managed_challenge\", \"expression\": \"(http.request.uri.path contains \\\"/.env\\\" or http.request.uri.path contains \\\"/.git\\\")\", \"description\": \"Sensitive files\"}]}'"
  fi

  # Rate Limiting
  RL_ID=$(curl -s "$API/$ZONE/rulesets/phases/http_ratelimit/entrypoint" -H "Authorization: Bearer $TOKEN" | jq -r '.result.id // empty')
  if [ -n "$RL_ID" ]; then
    run "Rate Limiting (全局限流 + 暴力破解防护)" \
      "curl -s -X PUT '$API/$ZONE/rulesets/$RL_ID' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"rules\": [{\"action\": \"block\", \"expression\": \"true\", \"description\": \"Global: 100req/10s\", \"ratelimit\": {\"characteristics\": [\"ip.src\"], \"period\": 10, \"requests_per_period\": 100, \"mitigation_timeout\": 10}}, {\"action\": \"block\", \"expression\": \"(http.request.uri.path contains \\\"/wp-login\\\" or http.request.uri.path contains \\\"/admin\\\")\", \"description\": \"Brute Force: 5req/10s\", \"ratelimit\": {\"characteristics\": [\"ip.src\"], \"period\": 10, \"requests_per_period\": 5, \"mitigation_timeout\": 60}}]}'"
  fi

  # Polish
  run "Polish → lossless" \
    "curl -s -X PATCH '$API/$ZONE/settings/polish' -H 'Authorization: Bearer $TOKEN' -H 'Content-Type: application/json' -d '{\"value\": \"lossless\"}'"
}

case "$PRIORITY" in
  p0) apply_p0 ;;
  p1) apply_p1 ;;
  all) apply_p0; apply_p1 ;;
  *) echo "Unknown priority: $PRIORITY (use p0, p1, or all)" ;;
esac
