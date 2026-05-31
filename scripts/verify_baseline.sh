#!/bin/bash
# Cloudflare 验证脚本——比对基线
# 用法: ./verify_baseline.sh <ZONE_ID> <API_TOKEN> [baseline_file]

ZONE="$1"
TOKEN="$2"
API="https://api.cloudflare.com/client/v4/zones"

verify_setting() {
  local key="$1" expected="$2"
  local actual=$(curl -s "$API/$ZONE/settings/$key" -H "Authorization: Bearer $TOKEN" | jq -r '.result.value // "N/A"' 2>/dev/null)
  if [ "$actual" = "$expected" ]; then
    echo "  ✅ $key: $expected"
  elif [ "$actual" = "N/A" ]; then
    echo "  ⚠️  $key: N/A (not available)"
  else
    echo "  ❌ $key: expected=$expected actual=$actual"
  fi
}

verify_complex() {
  local key="$1" expected="$2"
  local actual=$(curl -s "$API/$ZONE/settings/$key" -H "Authorization: Bearer $TOKEN" | jq -c '.result.value' 2>/dev/null)
  if [ "$actual" = "$expected" ]; then
    echo "  ✅ $key: matched"
  else
    echo "  ❌ $key: expected=$expected actual=$actual"
  fi
}

echo "╔══════════════════════════════════════╗"
echo "║  Cloudflare 基线验证                  ║"
echo "╚══════════════════════════════════════╝"
echo ""

echo "━━━ ⚡ 快 ━━━"
verify_setting "brotli" "on"
verify_setting "rocket_loader" "on"
verify_setting "early_hints" "on"
verify_setting "cache_level" "aggressive"
verify_setting "http2" "on"
verify_setting "http3" "on"

echo ""
echo "━━━ 🛡️ 安 ━━━"
verify_setting "security_level" "high"
verify_setting "ssl" "strict"
verify_setting "min_tls_version" "1.2"
verify_setting "tls_1_3" "on"
verify_setting "browser_check" "on"
verify_setting "always_use_https" "on"

echo ""
echo "  HSTS:"
hsts=$(curl -s "$API/$ZONE/settings/security_header" -H "Authorization: Bearer $TOKEN" | jq '.result.value.strict_transport_security')
echo "    enabled: $(echo $hsts | jq -r .enabled)"
echo "    max_age: $(echo $hsts | jq -r .max_age)"
echo "    nosniff: $(echo $hsts | jq -r .nosniff)"

echo ""
echo "  WAF:"
waf_m=$(curl -s "$API/$ZONE/rulesets/phases/http_request_firewall_managed/entrypoint" -H "Authorization: Bearer $TOKEN" | jq '.result.rules | length' 2>/dev/null)
echo "    Managed Rules: ${waf_m:-0} 规则集"
waf_c=$(curl -s "$API/$ZONE/rulesets/phases/http_request_firewall_custom/entrypoint" -H "Authorization: Bearer $TOKEN" | jq '.result.rules | length' 2>/dev/null)
echo "    Custom Rules: ${waf_c:-0} 条"

echo ""
echo "━━━ ⚖️ 稳 ━━━"
verify_setting "always_online" "on"
verify_setting "h2_prioritization" "on"
rl=$(curl -s "$API/$ZONE/rulesets/phases/http_ratelimit/entrypoint" -H "Authorization: Bearer $TOKEN" | jq '.result.rules | length' 2>/dev/null)
echo "    Rate Limit Rules: ${rl:-0} 条"

echo ""
echo "━━━ 🔒 可靠 ━━━"
verify_setting "hotlink_protection" "on"
dnssec=$(curl -s "$API/$ZONE/dnssec" -H "Authorization: Bearer $TOKEN" | jq -r '.result.status')
echo "  DNSSEC: $dnssec"
ssl_cert=$(curl -s "$API/$ZONE/ssl/verification" -H "Authorization: Bearer $TOKEN" | jq -r '.result[0].certificate_status // "N/A"')
echo "  SSL Cert: $ssl_cert"

echo ""
echo "━━━ DNS 代理状态 ━━━"
curl -s "$API/$ZONE/dns_records?type=CNAME,A,AAAA" -H "Authorization: Bearer $TOKEN" | jq -r '[.result[]? | "  \(.name) (\(.type)): proxied=\(.proxied)"] | join("\n")'

echo ""
echo "🏁 验证完成"
