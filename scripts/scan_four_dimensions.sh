#!/bin/bash
# Cloudflare 四维扫描脚本 (Scan Four Dimensions)
# 用法: ./scan_four_dimensions.sh <ZONE_ID> <API_TOKEN> [output_format]
# output_format: json | table (default: json)

ZONE="$1"
TOKEN="$2"
FORMAT="${3:-json}"
API="https://api.cloudflare.com/client/v4/zones"

if [ -z "$ZONE" ] || [ -z "$TOKEN" ]; then
  echo '{"error": "Usage: scan_four_dimensions.sh <ZONE_ID> <API_TOKEN> [json|table]"}'
  exit 1
fi

scan_setting() {
  curl -s "$API/$ZONE/settings/$1" -H "Authorization: Bearer $TOKEN" | jq -r '.result.value // "N/A"' 2>/dev/null
}

scan_ruleset() {
  curl -s "$API/$ZONE/rulesets/phases/$1/entrypoint" -H "Authorization: Bearer $TOKEN" | jq '{count: (.result.rules | length), rules: [.result.rules[]? | {description, action, enabled, expression}]}' 2>/dev/null
}

# === 快 (Performance) ===
PERF="{"
for s in brotli early_hints rocket_loader polish mirage cache_level http2 http3; do
  val=$(scan_setting "$s")
  PERF="$PERF\"$s\": \"$val\","
done
minify=$(scan_setting "minify")
PERF="$PERF\"minify\": $minify}"

# === 安 (Security) ===
SEC="{"
for s in security_level ssl min_tls_version tls_1_3 browser_check always_use_https; do
  val=$(scan_setting "$s")
  SEC="$SEC\"$s\": \"$val\","
done
hsts=$(curl -s "$API/$ZONE/settings/security_header" -H "Authorization: Bearer $TOKEN" | jq '.result.value.strict_transport_security')
SEC="$SEC\"hsts\": $hsts,"
waf_managed=$(scan_ruleset "http_request_firewall_managed")
SEC="$SEC\"waf_managed\": $waf_managed,"
waf_custom=$(scan_ruleset "http_request_firewall_custom")
SEC="$SEC\"waf_custom\": $waf_custom}"

# === 稳 (Stability) ===
STAB="{"
rl=$(scan_ruleset "http_ratelimit")
STAB="$STAB\"rate_limit\": $rl,"
for s in always_online development_mode h2_prioritization; do
  val=$(scan_setting "$s")
  STAB="$STAB\"$s\": \"$val\","
done
STAB="${STAB%,}}"

# === 可靠 (Reliability) ===
RELI="{"
ssl_verify=$(curl -s "$API/$ZONE/ssl/verification" -H "Authorization: Bearer $TOKEN" | jq '[.result[]? | {hostname, certificate_status}]')
RELI="$RELI\"ssl_certs\": $ssl_verify,"
dnssec=$(curl -s "$API/$ZONE/dnssec" -H "Authorization: Bearer $TOKEN" | jq '{status: .result.status}')
RELI="$RELI\"dnssec\": $dnssec,"
hotlink=$(scan_setting "hotlink_protection")
RELI="$RELI\"hotlink\": \"$hotlink\","
dns_records=$(curl -s "$API/$ZONE/dns_records?type=CNAME,A,AAAA" -H "Authorization: Bearer $TOKEN" | jq '[.result[]? | {name, type, proxied}]')
RELI="$RELI\"dns_proxy_status\": $dns_records}"

# === Zone Info ===
zone_info=$(curl -s "$API/$ZONE" -H "Authorization: Bearer $TOKEN" | jq '{name: .result.name, status: .result.status, plan: .result.plan.name}')

# === Output ===
if [ "$FORMAT" = "table" ]; then
  echo "=== Zone: $(echo $zone_info | jq -r .name) ($(echo $zone_info | jq -r .plan)) ==="
  echo ""
  echo "--- ⚡ 快 (性能) ---"
  echo "$PERF" | jq -r 'to_entries[] | "  \(.key): \(.value)"'
  echo ""
  echo "--- 🛡️ 安 (安全) ---"
  echo "$SEC" | jq -r 'to_entries[] | "  \(.key): \(.value)"'
  echo ""
  echo "--- ⚖️ 稳 (稳定) ---"
  echo "$STAB" | jq -r 'to_entries[] | "  \(.key): \(.value)"'
  echo ""
  echo "--- 🔒 可靠 (可靠性) ---"
  echo "$RELI" | jq -r 'to_entries[] | "  \(.key): \(.value)"'
else
  jq -n \
    --argjson zone "$zone_info" \
    --argjson perf "$PERF" \
    --argjson sec "$SEC" \
    --argjson stab "$STAB" \
    --argjson reli "$RELI" \
    '{zone: $zone, performance: $perf, security: $sec, stability: $stab, reliability: $reli}'
fi
