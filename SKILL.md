---
name: cloudflare-optimizer
description: |
  Cloudflare zone security and performance optimization using the 591 Agent framework and Sun Tzu principles. Runs a four-dimension PDCA scan: Performance/Security/Stability/Reliability to economic ranking to API-driven fix to verification to baseline archiving. Triggers: "/591 Cloudflare优化", "检查安全基线", "转入后待办", "Cloudflare PDCA", "audit WAF", "对比两个zone", or any request to secure/optimize/audit a Cloudflare zone.
workflow: |
  1.察省(Scan): four-dimension scan with DNS proxy root-cause check
  2.策省(Plan): P0 defense → P1 hardening → P2 refinement by economic index
  3.谏省(Review): 4-question precheck with degradation chain
  4.九部(Execute): 兵部/工部/刑部/户部 agent delegation by domain
  5.验省(Verify): baseline comparison → pass/degraded/failed/pending
  6.进院(Archive): write baseline to memory, register deferred triggers
enabled: true
---

# Cloudflare Optimizer (591 × Sun Tzu)

**Type:** Scenario — end-to-end zone optimization

This skill encodes two complete PDCA cycles of battle-tested Cloudflare optimization (cnps.com Pro + laotzu.ai Free), generalized into a reusable workflow.

## First Principles

```
一个 HTTP 请求 = 传输 + 计算 + 返回

快   = min(传输延迟 + 计算延迟 + 渲染延迟)
安   = 拒绝恶意 + 加密合法 + 不泄露信息
稳   = 容量 > 峰值 + 优雅降级 + 快速自愈
可靠 = 配置正确 + 证书有效 + 冗余存在
```

**Root cause hierarchy:** DNS proxy (orange cloud) > WAF rules > TLS > HSTS > performance settings. Always check DNS proxy status FIRST—without it, CDN/WAF/caching/rate-limiting are all bypassed. The hierarchy is restated and actioned in Phase 1 pre-check 4.

## Workflow

### Phase 1: 察省 — Four-Dimension Scan

Run `scripts/scan_four_dimensions.sh <ZONE_ID> <API_TOKEN>` to capture settings across the four dimensions.

**Critical pre-checks before any scan (run sequentially, stop on first failure):**

1. **Verify API token:**
   ```bash
   curl -s "https://api.cloudflare.com/client/v4/user/tokens/verify" \
     -H "Authorization: Bearer $TOKEN" | jq '{id: .result.id, status: .result.status}'
   ```
   If `.result.status` is not `"active"`, **STOP**. Prompt user: "Token verification failed. Please generate a new token at https://dash.cloudflare.com/profile/api-tokens with the 5 permissions listed in Token Requirements below."

2. **Get zone ID:**
   ```bash
   curl -s "https://api.cloudflare.com/client/v4/zones?name=$DOMAIN" \
     -H "Authorization: Bearer $TOKEN" | jq -r '.result[0].id'
   ```
   If this returns `null` or empty, **STOP**. Prompt user: "Zone `${DOMAIN}` not found in this account. Verify the domain is active in Cloudflare and the token has Zone:Read permission."

3. **Check plan:**
   ```bash
   curl -s "https://api.cloudflare.com/client/v4/zones/$ZONE" \
     -H "Authorization: Bearer $TOKEN" | jq '.result.plan.name'
   ```
   Store plan (`Free`, `Pro`, `Business`, `Enterprise`) for gating later phases.

4. **Check DNS proxy status (MOST IMPORTANT):**
   ```bash
   curl -s "https://api.cloudflare.com/client/v4/zones/$ZONE/dns_records?type=A&type=AAAA&type=CNAME" \
     -H "Authorization: Bearer $TOKEN" | jq '[.result[]? | {name, type, proxied}]'
   ```
   If ALL A/CNAME records show `proxied: false` (gray cloud), immediately flag this as the root cause and explain to the user that switching to orange cloud is the prerequisite for ~70% of optimizations (WAF, CDN, caching, rate limiting, minify, hotlink, H2 prioritization, early hints, rocket loader).

**Advise against switching to orange cloud if:**
- Origin is Vercel/Netlify (may have CNAME flattening conflict)
- Custom SSL certificate is configured at origin
- Origin server has IP whitelisting that would block Cloudflare IPs

### Phase 2: 策省 — Economic Ranking

Rank fixes by: `economic_index = benefit / cost`, where benefit = `performance×0.25 + security×0.35 + stability×0.25 + reliability×0.15`.

Use the priority matrix in `references/economy_ranking.md` for the full mapping.

**Default priority (gated by plan from Phase 1):**
- **P0 (defense layer):** TLS 1.2, HSTS, Security Level→high, Rocket Loader, Early Hints, Always Online, H2 Prioritization, Hotlink, Minify — all Free-plan compatible
- **P1 (hardening layer):** WAF Managed Rules (Free+), WAF Custom Rules (Pro+), Rate Limiting (Free+), Polish lossless (Pro+) — some Free-plan available; requires DNS proxy
- **P2 (refinement layer):** Mirage (Pro+), Image Resizing, Bot Management — requires higher plan

**Sun Tzu mapping:** Read `references/sun_tzu_principles.md` for decision heuristics.

### Phase 3: 谏省 — Pre-execution Review

For each planned fix, answer four questions:
1. Will this disrupt existing business? (DNS proxy toggle can!)
2. Does it conflict with other rules? (PUT replaces entire rulesets — read current rules first)
3. Does the current plan + token have permission?
4. Is the zone locked (transfer/migration)?

**Degradation chain on API failure:**
- `"not entitled"` → remove advanced fields, retry with reduced parameters
- `"WAF Migration"` → cannot API-fix; log as manual Dashboard task at `https://dash.cloudflare.com/.../security/waf`
- `"unauthorized"` (9109) → could be invalid token, expired token, or missing permission; prompt user to verify token and add the specific missing permission
- `modified_on: null` → zone locked (transfer in progress); mark as deferred trigger for `<domain> 转入后待办`
- 3 consecutive same errors → skip, record to baseline as deferred

### Phase 4: 九部 — Execute

Run `scripts/apply_fixes.sh <ZONE_ID> <API_TOKEN> <p0|p1|all> [dry-run]`.

The script auto-validates token, zone, plan, and DNS proxy before executing. If DNS is not proxied, it emits a prominent warning that ~70% of fixes will have no effect.

**Execution agents by domain (for manual step-by-step mode):**
- 兵部 (Defense): WAF rules, HSTS, TLS, Security Level
- 工部 (Engineering): Minify, Rocket Loader, Polish, Mirage, Brotli
- 刑部 (Enforcement): Rate Limiting, Hotlink, attack UA blocking
- 户部 (Resources): DNSSEC, certificates, DNS records

Load `references/api_reference.md` before executing any fixes for exact endpoints, payloads, and error codes.

### Phase 5: 验省 — Verify

Run `scripts/verify_baseline.sh <ZONE_ID> <API_TOKEN>` for the full verification report.

Verdicts:
- ✅ **Pass:** actual = target
- ⚠️ **Degraded:** non-optimal but plan-limited (e.g., Free plan can't do Polish) — note limitation, no action needed
- ❌ **Failed:** actual ≠ target and NOT plan-limited — investigate root cause; manual rollback via Dashboard at `https://dash.cloudflare.com/.../security` if needed
- ⏳ **Pending:** external dependency unsatisfied (transfer in progress) — register deferred trigger

If no baseline file exists yet (first run), verify against recommended defaults from Phase 2 and note this in the output. The baseline will be created in Phase 6.

### Phase 6: 进院 — Archive

Write baseline to the project memory directory. The path convention is:
`/Users/weiqinguang/.claude/projects/-Users-weiqinguang/memory/security_baseline_<domain_with_underscores>.md`

Update `MEMORY.md` (the memory index file) with a one-line entry linking to the new baseline. Register deferred triggers:
- `检查 <domain> 安全基线` → re-scan + diff against saved baseline
- `<domain> 转入后待办` → execute only items deferred due to transfer lock

## Token Requirements

Before starting, ask the user for an API token or use an existing one from conversation. Instructions for the user:

```
Create at: https://dash.cloudflare.com/profile/api-tokens
→ Custom token → Add these 5 permissions:
  Zone → DNS → Read
  Zone → Web Application Firewall (WAF) → Edit
  Zone → SSL and Certificates → Edit
  Zone → Zone Settings → Edit
  Zone → Zone → Read
→ Limit to the target zone
```

**Note:** Zone Settings requires **Edit** (not Read) because the scripts PATCH zone settings.

If the user provides a token that returns `9109` or `"unauthorized"`, identify which specific permission is missing and ask them to add only that one.

## Mode Triggers

| User says | Action |
|-----------|--------|
| `/591 Cloudflare优化 <domain>` | Full 6-phase PDCA with fixes |
| `检查 <domain> 安全基线` | Phase 1+5 only (scan + verify, no fixes) |
| `Cloudflare PDCA <domain>` | Same as `/591 Cloudflare优化` (alias) |
| `<domain> 转入后待办` | Execute only items deferred due to transfer lock |
| `检查 <domain> WAF` | Deep-dive single dimension: scan WAF managed + custom rulesets, compare against OWASP baseline, report missing rules |
| `对比 <domain1> <domain2>` | Cross-zone comparison: run Phase 1 on both zones, produce side-by-side table of all settings, highlight differences |

### Unimplemented Trigger Procedures

**`检查 <domain> WAF` (WAF deep-dive):**
1. Get all available managed rulesets: `GET /zones/$ZONE/rulesets?kind=managed`
2. Check current deployment: `GET /zones/$ZONE/rulesets/phases/http_request_firewall_managed/entrypoint`
3. Check custom rules: `GET /zones/$ZONE/rulesets/phases/http_request_firewall_custom/entrypoint`
4. Report: which managed rulesets are deployed vs available; custom rule count and coverage (path traversal, SQLi, XSS, attack UAs, sensitive files)
5. Recommend: missing managed rulesets to deploy, custom rules to add

**`对比 <domain1> <domain2>` (cross-zone comparison):**
1. Run Phase 1 scan on both zones (in parallel if two tokens available)
2. Produce side-by-side markdown table: setting | domain1 | domain2 | status (✅ match / ❌ differ)
3. Highlight: DNS proxy differences, WAF coverage gaps, plan-level feature gaps
4. Summary: which zone is more secure, specific actions to bring the weaker zone up to parity

## Quick Start (with script)

```bash
# 0. Validate prerequisites
ZONE="<zone_id>"
TOKEN="<api_token>"

# Verify token
curl -s "https://api.cloudflare.com/client/v4/user/tokens/verify" \
  -H "Authorization: Bearer $TOKEN" | jq '{status: .result.status}'

# Verify zone exists
curl -s "https://api.cloudflare.com/client/v4/zones/$ZONE" \
  -H "Authorization: Bearer $TOKEN" | jq '{name: .result.name, plan: .result.plan.name}'

# 1. Scan
bash scripts/scan_four_dimensions.sh "$ZONE" "$TOKEN" table

# 2. Execute P0 (safe, always-available fixes)
bash scripts/apply_fixes.sh "$ZONE" "$TOKEN" p0

# 3. Execute P1 (needs DNS proxy; auto-skips if plan insufficient)
bash scripts/apply_fixes.sh "$ZONE" "$TOKEN" p1

# 4. Verify
bash scripts/verify_baseline.sh "$ZONE" "$TOKEN"
```

Do NOT use the scripts if the user wants interactive control over each fix — instead, make each API call individually with explanation.

## References

| File | When to load |
|------|-------------|
| `references/api_reference.md` | Before any API call — endpoints, payloads, error codes, token permissions |
| `references/economy_ranking.md` | During Phase 2 (策省) — full priority matrix, plan capability factors, degradation chain |
| `references/sun_tzu_principles.md` | During Phase 2+3 (策省+谏省) — decision heuristics, anti-patterns, defense-in-depth layers |
