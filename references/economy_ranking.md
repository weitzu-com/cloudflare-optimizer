# Cloudflare 经济性排序算法

> 基于「以正合，以奇胜」——孙武

## 核心公式

```
投入成本 = API调用次数 × (1 / 套餐权限因子)
  -- 权限因子越高 = 套餐越高级 = 单次API投入越低
  -- Free=0.4, Pro=0.7, Business=1.0
四维收益 = 快×0.25 + 安×0.35 + 稳×0.25 + 可靠×0.15
  -- 每个维度评分 0-1 (基于修复前后改善幅度)
经济指数 = 收益 / 成本
  -- 指数越高越优先

注意：公式用于 P1/P2 内部排序。P0 始终优先执行（属于「先为不可胜」防线原则），
不受经济指数影响。
```

## 套餐权限因子

| 套餐 | 因子 | WAF规则 | RateLimit | Polish | Mirage | DNSSEC |
|------|------|---------|-----------|--------|--------|--------|
| Free | 0.4 | 1托管 | 1条 | ❌ | ❌ | ❌ |
| Pro | 0.7 | 全部 | 2条+ | lossless | ✅ | ✅ |
| Business | 1.0 | 全部+自定义 | 全部 | ✅ | ✅ | ✅ |

## 优先级矩阵

### P0——防线层（「先为不可胜」）
全部 Free 套餐可用，无论 DNS 是否代理都生效。

| 修复项 | API | 生效条件 | 收益 |
|--------|-----|---------|------|
| TLS Min → 1.2 | PATCH | 始终 | 消除POODLE/BEAST |
| HSTS 启用 | PATCH | 始终 | 防SSL降级 |
| Security Level → high | PATCH | DNS层 | 挑战高威胁IP |
| Rocket Loader | PATCH | 需代理 | JS延迟加载 |
| Early Hints | PATCH | 需代理 | 预加载资源 |
| Always Online | PATCH | 始终 | 源站故障时兜底 |
| H2 Prioritization | PATCH | 需代理 | 请求优先级 |
| Hotlink Protection | PATCH | 需代理 | 防盗链 |
| Auto Minify | PATCH | 需代理 | 页面缩小30% |

### P1——加固层（「以奇胜」）
Free+ 可用（Pro 增强），需要 DNS 代理。

| 修复项 | API | 套餐 | 收益 |
|--------|-----|------|------|
| WAF Managed Rules | PUT entrypoint | Free+ (Free 限1规则集) | OWASP基线 |
| WAF Custom Rules | PUT ruleset | Pro+ | 精确攻击面 |
| Rate Limiting | PUT ruleset | Free+ (Free 限1条) | DDoS/暴力破解 |
| Polish lossless | PATCH | Pro+ | 无损图片压缩 |

### P2——精进层（「治众如治寡」）
Pro+ 可用（部分 Business 专属）。

| 修复项 | 套餐要求 | 说明 |
|--------|---------|------|
| Mirage 移动优化 | Pro | 移动端图片懒加载+尺寸适配 |
| Image Resizing | Business | 动态图片尺寸变换 |
| Advanced Rate Limiting | Business | 带 counting_expression 的高级限流 |
| Bot Management | Business | 机器人检测与管理 |

## 降级策略

当 API 返回错误时的处理链：

1. `"not entitled"` → 移除高级参数，降级重试
2. `"WAF Migration"` → 转 Dashboard 手动操作
3. `"unauthorized"` → 提示补充 Token 权限
4. `"locked"` (modified_on=null) → 标记「转入/迁移锁定」
5. 连续 3 次同一错误 → 跳过该项，记录待办
