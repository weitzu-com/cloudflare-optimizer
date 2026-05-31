# Cloudflare API 速查表

## API 端点

Base URL: `https://api.cloudflare.com/client/v4`

### Zone

| 操作 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 按名称查找 Zone | GET | `/zones?name=<domain>` | 返回 Zone ID |
| 获取 Zone 信息 | GET | `/zones/:zone` | 套餐/状态等 |
| 获取所有 Zone | GET | `/zones?per_page=50` | Token 可见范围 |

### Zone Settings (PATCH)

**PATCH 请求格式**: `PATCH /zones/:zone/settings/:setting_id` with body `{"value": <new_value>}`

示例: `curl -X PATCH ".../settings/min_tls_version" -d '{"value": "1.2"}'`

| Setting ID | 类型 | Free | Pro | 默认值 | 推荐值 |
|------------|------|------|-----|--------|--------|
| `security_level` | string | ✅ | ✅ | medium | **high** |
| `ssl` | string | ✅ | ✅ | flexible | **strict** |
| `min_tls_version` | string | ✅ | ✅ | 1.0 | **1.2** |
| `tls_1_3` | string | ✅ | ✅ | on | on |
| `security_header` | object | ✅ | ✅ | disabled | **HSTS on** |
| `browser_check` | string | ✅ | ✅ | on | on |
| `always_use_https` | string | ✅ | ✅ | off | **on** |
| `rocket_loader` | string | ✅ | ✅ | off | **on** |
| `early_hints` | string | ✅ | ✅ | off | **on** |
| `minify` | object | ✅ | ✅ | all off | **all on** |
| `polish` | string | ❌ | ✅ | off | **lossless** |
| `mirage` | string | ❌ | ✅ | off | **on** |
| `brotli` | string | ✅ | ✅ | on | on |
| `cache_level` | string | ✅ | ✅ | standard | aggressive |
| `always_online` | string | ✅ | ✅ | off | **on** |
| `hotlink_protection` | string | ✅ | ✅ | off | **on** |
| `h2_prioritization` | string | ✅ | ✅ | off | **on** |
| `http2` | string | ✅ | ✅ | on | on |
| `http3` | string | ✅ | ✅ | on | on |

### HSTS 配置

```json
{
  "value": {
    "strict_transport_security": {
      "enabled": true,
      "max_age": 15552000,
      "include_subdomains": true,
      "preload": false,
      "nosniff": true
    }
  }
}
```

### Rulesets

| 阶段 | 路径 | 用途 |
|------|------|------|
| `http_request_firewall_managed` | `/zones/:zone/rulesets/phases/<phase>/entrypoint` | WAF 托管规则 |
| `http_request_firewall_custom` | 同上 | WAF 自定义规则 |
| `http_ratelimit` | 同上 | 速率限制 |
| `ddos_l7` | 同上 | DDoS L7 防护 |
| `http_request_sanitize` | 同上 | URL 规范化 |
| `http_response_headers_transform` | 同上 | 响应头变换 |

### 常见 Ruleset ID

获取实际 ID: `GET /zones/:zone/rulesets?kind=managed`

| 名称 | 典型阶段 |
|------|---------|
| Cloudflare OWASP Core Ruleset | `http_request_firewall_managed` |
| Cloudflare Managed Ruleset | `http_request_firewall_managed` |
| Cloudflare Managed Free Ruleset | `http_request_firewall_managed` |
| Cloudflare Exposed Credentials Check | `http_request_firewall_managed` |
| Cloudflare Normalization Ruleset | `http_request_sanitize` |
| DDoS L7 ruleset | `ddos_l7` |

### WAF 表达式速查

| 攻击类型 | 表达式 | 操作符限制 |
|----------|--------|-----------|
| 威胁分数 | `(cf.threat_score ge 14)` | Free/Pro ✅ |
| 威胁分数区间 | `(cf.threat_score ge 5 and cf.threat_score lt 14)` | Pro+ |
| 路径遍历 | `(http.request.uri.path contains "../")` | Free/Pro ✅ |
| SQL注入 | `(http.request.uri.query contains "union select")` | Free/Pro ✅ |
| XSS | `(http.request.uri.query contains "<script>")` | Free/Pro ✅ |
| 攻击工具 UA | `(http.user_agent contains "sqlmap")` | Free/Pro ✅ |
| 敏感文件 | `(http.request.uri.path contains "/.env")` | Free/Pro ✅ |
| 正则匹配 | `(http.request.uri.path matches "...")` | Business+ |

### Rate Limiting

```json
{
  "action": "block",
  "expression": "<condition>",
  "ratelimit": {
    "characteristics": ["ip.src"],
    "period": 10,
    "requests_per_period": 100,
    "mitigation_timeout": 10
  }
}
```

| 参数 | 说明 | Pro 可用 |
|------|------|---------|
| `characteristics` | 计数键: ip.src, cf.colo.id | ✅ |
| `period` | 计数窗口(秒) | 10/60/120 |
| `requests_per_period` | 窗口内最大请求数 | ✅ |
| `mitigation_timeout` | 封禁时间(秒) | ✅ |
| `counting_expression` | 高级计数条件 | ❌ (Business+) |

## 常见陷阱速查

| 陷阱 | 根因 | 快速修复 |
|------|------|---------|
| DNS 灰色云（所有CNAME/A记录 `proxied: false`） | 流量直通源站，WAF/CDN/缓存/限流全部旁路 | Dashboard→DNS→点击灰色云→变为橙色云 |
| Next.js trailing slash 误伤静态文件 | `trailingSlash: true` 导致 robots.txt/sitemap.xml 301重定向 | Cloudflare Transform Rule 或 vercel.json `"trailingSlash": false` |
| Token 用 Read 做 PATCH | Zone Settings 返回 success 但实际不生效 | Token 必须 Zone Settings → **Edit** |
| Free 套餐部署了 Pro 规则 | API 返回 `not entitled` | 先 `GET /zones/:zone` → 检查 `.result.plan.name` |
| WAF PUT 覆盖已有规则 | 不知道入口点已有规则 | 先 GET entrypoint → 合并规则 → 再 PUT |

## API Token 最小权限（5行）

创建地址: `https://dash.cloudflare.com/profile/api-tokens`

| 权限 | 级别 | 用途 |
|------|------|------|
| Zone → DNS | Read | 读取 DNS 记录 |
| Zone → Web Application Firewall (WAF) | Edit | 部署/修改 WAF 规则 |
| Zone → SSL and Certificates | Edit | 修改 TLS/SSL 设置 |
| Zone → Zone Settings | **Edit** | 修改 Zone 配置（脚本执行 PATCH 需要 Edit 权限） |
| Zone → Zone | Read | 读取 Zone 基本信息 |

## 常见错误码

| 错误 | 含义 | 处理 |
|------|------|------|
| `9109` | Token 无效/过期/权限不足 | 1)验证Token是否active 2)检查权限是否匹配 3)重新生成Token |
| `10003` | 找不到 entrypoint | zone 未完成 WAF 迁移，需在 Dashboard 手动操作 |
| `"not entitled"` | 套餐不支持该功能或参数 | 降级参数（如移除counting_expression） |
| `"WAF Migration"` | WAF 引擎迁移中 | 转 Dashboard: Security→WAF→点击迁移 |
| `modified_on: null` | 设置被锁定 | 域名转入/迁移中，记录待办，转入完成后触发 |

## DNS 记录 API

| 操作 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 列出 DNS 记录 | GET | `/zones/:zone/dns_records?type=A&type=AAAA&type=CNAME` | 用重复参数指定类型 |
| 修改 DNS 记录 | PATCH | `/zones/:zone/dns_records/:record` | 可切换 proxy 开关 |
| 检查 DNSSEC | GET | `/zones/:zone/dnssec` | 返回 status: active/pending/disabled |

## WAF 部署完整流程

1. 获取可用 managed rulesets: `GET /zones/:zone/rulesets?kind=managed`
2. 获取当前 entrypoint: `GET /zones/:zone/rulesets/phases/http_request_firewall_managed/entrypoint`
3. 如果 `.result` 为 null（未部署），直接 PUT entrypoint
4. 如果 `.result.rules` 已有规则，获取 `.result.id` 后 PUT 该 ruleset（需合并现有规则）
5. 所有 PUT 操作会完整替换规则列表，务必先 GET 当前状态
