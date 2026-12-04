# 单端口公网接入与内置网关

本文说明 DSH Mobile 如何用插件内置的 Node 网关，把 helper 和多个 DSH 实例发布到公网。默认的 Tailscale Serve 也会经过这个网关。

## 结构

```text
手机/浏览器
  │ HTTPS
  ▼
任选一种入口：Tailscale Serve/Funnel、Cloudflare Tunnel、TryCloudflare、frp
  │ 都只指向 127.0.0.1:39770
  ▼
插件内置网关（Basic Auth）
  ├─ /dsh/v1/p/*  -> helper 127.0.0.1:39765
  ├─ /dsh/v1/*    -> DSH 实例 1 127.0.0.1:3080
  └─ /dsh/v2/*    -> DSH 实例 2 127.0.0.1:3081
```

- 网关由插件作为独立 Node 进程启动和守护，不需要 Caddy、nginx 或其他反向代理。
- `v1` 是第一个实例，`v2`、`v3` 依次分配。
- helper 固定在 `/dsh/v1/p`。
- DSH 和 helper 只监听回环地址；公网只能经过网关。
- 网关未运行或未设置密码时，所有公网入口默认不可用。

## 路径

| 公网路径 | 目标 |
| --- | --- |
| `https://<入口>/dsh/v1/` | DSH 实例 1 |
| `https://<入口>/dsh/v1/p/<secret>/` | helper 永久入口 |
| `https://<入口>/dsh/v1/p/v1/status` | helper 状态 |
| `https://<入口>/dsh/v1/p/v1/events` | helper 事件 |
| `https://<入口>/dsh/v1/p/v1/stream` | helper SSE |
| `https://<入口>/dsh/v1/p/v1/instances/<id>/token` | helper token |
| `https://<入口>/dsh/v2/` | DSH 实例 2 |

## 设置网关

1. 打开 DSH 的 **Settings → DSH 移动端**。
2. 在“内置网关”卡片填写：
   - 监听地址：默认 `127.0.0.1:39770`；
   - 用户名：默认 `dsh`；
   - 密码：自己设置，建议至少 16 个字符或使用密码管理器生成。
3. 点“保存”。插件会：
   - 用 scrypt 生成密码哈希，只保存哈希；
   - 写 `~/.dsh-mobile-remote/gateway.json`；
   - 启动或重启内置网关进程；
   - 探测 `http://127.0.0.1:39770/__dsh_gateway/healthz`，必须返回 `401` 才认为认证生效。
4. 网关进程由插件监督，日志在 `~/.dsh-mobile-remote/gateway.log`。DSH 重启后会自动复用。

网关密码只在每台手机第一次添加设备时输入一次；App 会加密保存，不需要每次从电脑复制。

## 各入口怎么指向网关

### Tailscale Serve / Funnel

```bash
# 只启用一种
tailscale funnel --bg --yes --https=443 http://127.0.0.1:39770
# 或
tailscale serve --bg --https=443 http://127.0.0.1:39770

# 两者同时启用
tailscale funnel --bg --yes --https=443 http://127.0.0.1:39770
tailscale serve --bg --https=8443 http://127.0.0.1:39770
```

Funnel 只需要一个 443 端口；helper 和实例各占一个 Funnel 端口的问题不再存在。

### Cloudflare 命名隧道

```yaml
tunnel: <tunnel-id>
credentials-file: <credentials.json>

ingress:
  - hostname: dsh.example.com
    service: http://127.0.0.1:39770
  - service: http_status:404
```

一个域名、一个规则即可。

### TryCloudflare

```bash
cloudflared tunnel --url http://127.0.0.1:39770
```

一个随机域名同时访问 helper 和 DSH。注意官方不支持 SSE，实时通知会退化为 15 分钟轮询。

### frp + 国内 VPS

```toml
[[proxies]]
name = "dsh"
type = "https"
customDomains = ["dsh.example.com"]

[proxies.plugin]
type = "https2http"
localAddr = "127.0.0.1:39770"
crtPath = "<证书 fullchain.pem>"
keyPath = "<证书 privkey.pem>"
# 不要写 hostHeaderRewrite = "127.0.0.1"
```

一个域名、一个代理，路径和认证都由内置网关处理。

## 手机 App

1. 在插件页面设置网关用户名和密码。
2. 扫描任意一个入口的永久入口二维码。
3. App 第一次连接时会弹出“网关登录”；输入一次密码。
4. App 把密码保存在 Android Keystore，之后自动认证，不再要求复制。
5. 扫码的入口可达时，App 会从 `/v1/status` 自动登记其他已启用入口。
6. 在机器管理页的“连接入口”里切换；当前入口失败时会自动尝试其他入口。

只有以下情况需要重新输入或重新扫码：

- 在插件里重置了网关密码；
- 换手机或清除了 App 数据；
- 轮换了配对密钥；
- TryCloudflare 等随机地址变化。

## 安全边界

- 永久入口 `/dsh/v1/p/<secret>/` 是 bearer 凭据；网关密码是独立的一层。
- 即使链接泄露，没有网关密码也进不了 DSH；即使密码泄露，没有永久链接或 DSH token 也进不了具体实例。
- 网关密码只在首次添加设备时输入一次，App 加密保存；不需要每次从电脑复制。
- 网关只监听回环地址；DSH 和 helper 也只监听回环地址。
- 网关不记录访问日志，避免 `/p/<secret>/` 和 `?token=` 进入日志。
- 无凭据访问 `/__dsh_gateway/healthz` 必须是 401；返回 200 表示认证漏配，插件会禁用入口。
- 终端权限很大；建议 DSH 使用受限用户/容器，并尽量不把终端暴露给不信任的人。

## 排障

| 现象 | 处理 |
| --- | --- |
| 页面 502 | 网关在运行但 DSH/helper 端口不对，检查实例端口和 `gateway.json` |
| 页面 401 | 正常，表示 Basic Auth 生效；输入网关密码 |
| 无凭据也能打开 | 认证漏配，插件应显示 `gateway-auth-bypass` 并禁用入口 |
| 网关未运行 | 在插件页面点“保存”重启；仍失败时看 `gateway.log` |
| App 首次连接 401 | 输入插件里设置的网关密码 |
| App 子资源一直 401 | 确认 WebView 的 Basic Auth 回调生效；必要时用系统浏览器验证 |
| SSE 不通 | TryCloudflare 不支持 SSE；命名隧道/frp 需真机验收 |
| 旧二维码失效 | 路径已改为 `/dsh/v1/p`，重新扫码 |
