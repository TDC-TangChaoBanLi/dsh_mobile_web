# 单端口公网接入与内置网关

本文说明 DSH Mobile 如何用插件内置的 Node 网关，把 helper 和多个 DSH 实例发布到公网。默认的 Tailscale Serve 也会经过这个网关。端口和地址的固定名称见 [端口与地址名称](ports-and-urls.md)。

> 公网暴露意味着任何知道地址的人都能尝试登录，插件不能保证绝对安全。密码爆破、带宽型 DDoS、扫描器、隧道日志泄露和 DSH 自身漏洞都属于残余风险。上线前请阅读 [公网暴露安全说明](public-exposure-security.md)，并优先考虑只使用 Tailscale Serve。

## 结构

```text
手机/浏览器
  │ HTTPS
  ▼
任选一种入口：Tailscale Serve/Funnel、Cloudflare Tunnel、TryCloudflare、frp
  │ 都只指向 u_gateway_local
  ▼
插件内置网关（Basic Auth）
  ├─ path_helper      -> helper
  ├─ /dsh/v1/*        -> DSH 实例 1
  └─ /dsh/v2/*        -> DSH 实例 2
```

- 网关由插件作为独立 Node 进程启动和守护，不需要 Caddy、nginx 或其他反向代理。
- `path_helper` 固定为 `/dsh/p`；`path_instance` 为 `/dsh/v1`、`/dsh/v2`。
- DSH 和 helper 只监听回环地址；公网只能经过网关。
- 网关未运行或未设置密码时，所有公网入口默认不可用。
- 网关有密码尝试锁定、请求限速、并发上限和熔断；异常会写入安全事件，并通过 App 通知。安全阈值是隐藏配置，不在设置页提供编辑入口。

## 路径

| 公网路径 | 目标 |
| --- | --- |
| `https://<入口>/dsh/v1/` | DSH 实例 1 |
| `https://<入口>/dsh/p/<secret>/` | helper 永久入口 |
| `https://<入口>/dsh/p/v1/status` | helper 状态 |
| `https://<入口>/dsh/p/v1/events` | helper 事件 |
| `https://<入口>/dsh/p/v1/stream` | helper SSE |
| `https://<入口>/dsh/p/v1/instances/<id>/token` | helper token |
| `https://<入口>/dsh/v2/` | DSH 实例 2 |

## 设置网关

1. 打开 DSH 的 **Settings → DSH 移动端**。
2. 在“内置网关”卡片填写：
   - 监听地址：默认 `127.0.0.1:39770`，即 `u_gateway_local`；
   - 用户名：默认 `dsh`；
   - 密码：自己设置，建议至少 16 个字符或使用密码管理器生成。
3. 点“保存”。插件会：
   - 用 scrypt 生成密码哈希，只保存哈希；
   - 写 `~/.dsh-mobile-remote/gateway.json`；
   - 启动或重启内置网关进程；
   - 探测 `u_gateway_health`，必须返回 `401` 才认为认证生效。
4. 网关进程由插件监督，日志在 `~/.dsh-mobile-remote/gateway.log`。DSH 重启后会自动复用。

网关密码只在每台手机第一次添加设备时输入一次；App 会加密保存，不需要每次从电脑复制。服务器上的密码只能在服务器本机通过回环地址修改；公网入口和 App 都不提供修改服务器密码的操作。

## 网关地址和端口对公网接入的影响

内置网关的监听地址 `settings.gateway.listen` 只允许回环地址，默认是 `127.0.0.1:39770`，也就是 `u_gateway_local`。它是所有外部隧道的唯一本地目标，公开地址 `u_public` 则由外部隧道决定。

- 修改 `p_gateway` 后，`u_gateway_local` 随之变化；Tailscale 由插件自动改写目标，Cloudflare、frp、TryCloudflare 和手动 Serve 必须自己同步修改本地目标。
- 如果外部隧道仍指向旧端口，会出现 502，或者请求被送到 helper 后返回 `unknown path`。
- 公网地址和二维码是否变化取决于 `u_public`；只改网关本地端口时，公网地址通常不变，但外部隧道必须同步。
- 网关端口被其他程序占用或被系统保留时，插件不会自动换端口：设置页会显示 `gateway-port-in-use` 或 `gateway-port-permission`，并给出具体监听地址和网关日志。需要释放端口，或修改网关监听地址并同步所有外部隧道。

## Tailscale Serve 与 Funnel

插件把 Tailscale 接入方式分成两条：

| 接入方式 | 默认公网端口 | 端口限制 | 说明 |
| --- | --- | --- | --- |
| Tailscale Serve | `443`（`p_ts_serve`） | 任意可用 HTTPS 端口 | 只允许 tailnet 内访问 |
| Tailscale Funnel | `8443`（`p_ts_funnel`） | 只能是 `443`、`8443`、`10000` | 可公开到互联网 |

两条接入方式都在插件页面“接入方式”卡片里。端口可以直接在对应接入方式下修改并保存；插件会把旧端口的规则删除，再写入新端口。Funnel 保存非 `443`、`8443`、`10000` 的端口会直接报错。

Funnel 默认选 `8443`，原因是 Serve 默认占 `443`，把 Funnel 放在 `8443` 可以避免同一端口冲突。Tailscale Funnel 只开放三个端口，本插件需要占用其中一个，因此只剩两个可以给本机其他服务使用；其他服务不能和插件共用同一个端口的根路径。

插件只负责写 Serve/Funnel 规则，不会代替你在 Tailscale 控制台开启 Funnel、MagicDNS 或 HTTPS 证书。Funnel 需要控制台允许，证书未签发时页面会显示错误。

### 在插件里登记 Windows Tailscale 入口

Tailscale 在 Windows 宿主机、DSH 在 WSL 时，插件看不到 Windows 的 Tailscale，因此不要用插件里的 Tailscale Serve/Funnel 接入方式；改用“接入方式 → 类型 Manual”。

需要填写的信息只有两项：

| 字段 | 填什么 |
| --- | --- |
| 名称 | 任意显示名，例如 `Windows Tailscale` |
| 公网地址 | Windows Tailscale Serve/Funnel 实际使用的完整 HTTPS 地址，例如 `https://tdc.tail8df64c.ts.net:39761` |

公网地址必须和 Windows 上的规则一致：

- 用 Serve 的 39761：填 `https://<Windows 节点域名>:39761`；
- 用 Serve 的 443：填 `https://<Windows 节点域名>`；
- 用 Funnel 的 8443：填 `https://<Windows 节点域名>:8443`。

保存后，插件用这个地址生成永久入口和二维码。已添加的 Manual 入口可以在接入方式卡片里点“编辑”修改名称和公网地址，不需要删除重建。修改地址后要重新扫码。

Windows 上的规则仍然只有一条，本地目标必须是 `u_gateway_local`；不需要为 helper 和 DSH 各配一个端口。

插件里默认启用的“Tailscale 内网”和“Tailscale Funnel”接入方式在 WSL 里看不到 Windows 的 Tailscale，会显示 `tailscale-missing`。使用 Manual 入口时可以把这两条内置 Tailscale 接入方式禁用；即使不禁用，Manual 作为主入口时这些 Tailscale 专属错误也不会再阻塞“接入状态”。

### 手动命令

如果 Tailscale 不在 DSH 所在环境，插件无法自动写规则，可以手动执行：

```bash
# Tailscale 内网，默认 443
tailscale serve --bg --https=443 http://127.0.0.1:39770

# Tailscale Funnel，默认 8443；也可以换成 443 或 10000
tailscale funnel --bg --yes --https=8443 http://127.0.0.1:39770
```

两条命令的目标都必须是 `u_gateway_local`，不能指向 DSH 端口或已移除的 helper 端口。

### WSL + Windows Tailscale

DSH 在 WSL、Tailscale 装在 Windows 时，不需要再为 helper 和实例各写一条规则，只需要在 Windows 上写一条指向内置网关的规则：

```powershell
$ts = 'C:\Program Files\Tailscale\tailscale.exe'
& $ts serve --bg --https=443 http://127.0.0.1:39770
```

如果使用 Funnel：

```powershell
& $ts funnel --bg --yes --https=8443 http://127.0.0.1:39770
```

先在 Windows PowerShell 验证 Windows 能访问 WSL 的网关：

```powershell
curl.exe -i http://127.0.0.1:39770/__dsh_gateway/healthz
```

返回 `401` 才说明通了。若不通，先启用 WSL 镜像网络或做本机转发；不要直接把 Tailscale 目标改成 WSL 的网卡地址，因为内置网关按设计只监听 WSL 的 `127.0.0.1`。

Tailscale Serve 会保留公网 `Host`，所以 DSH 仍然需要信任这个域名。插件默认会在启动时把主入口域名写入当前 profile 的 `connection.trustedHosts`，通常不需要手动加 `--trusted-host`；页面提示 `trusted-host-missing` 时，点“自动写入 trusted-host”或按提示重启 DSH。

## Cloudflare 命名隧道

插件里的字段：

| 字段 | 作用 | URL 或名称从哪里来 |
| --- | --- | --- |
| 类型 | 选择 Cloudflare Tunnel | 决定生成哪段配置示例 |
| 名称 | 只用于插件页面显示 | 可以任意填写，不需要和 Cloudflare 隧道名一致 |
| 公网地址 | `u_public`，用于生成永久链接和二维码 | 来自 `ingress` 的 `hostname`，前面加 `https://` |

```yaml
tunnel: <tunnel-id>
credentials-file: <credentials.json>

ingress:
  - hostname: dsh.example.com
    service: http://127.0.0.1:39770
  - service: http_status:404
```

一个域名、一个规则即可。插件的“名称”不是 Cloudflare 的隧道名称；插件不读取也不修改 cloudflared 配置。

## TryCloudflare

```bash
cloudflared tunnel --url http://127.0.0.1:39770
```

- 插件里的“名称”只用于显示。
- 公网地址填 `cloudflared` 启动后打印出来的随机 HTTPS 地址，例如 `https://xxxx.trycloudflare.com`。
- 该地址每次启动可能变化，变化后要回插件更新“公网地址”。
- 插件不设置 TryCloudflare 的端口；公网端口由它自己分配，通常是 443。
- 官方不支持 SSE，实时通知会退化为 15 分钟轮询。

## frp + 国内 VPS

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

- 插件里的“名称”只用于显示，和 frpc 的 `name` 无关。
- 公网地址填 `customDomains` 对应的 HTTPS 地址，例如 `https://dsh.example.com`。
- `localAddr` 必须是 `u_gateway_local`。
- 插件不设置 frps/frpc 的公网端口；frp 的远程端口和证书由 frp 配置决定。

## 外部入口的端口

Cloudflare、TryCloudflare、frp 都没有“插件内的隧道端口”配置项。插件只保存公网地址 `u_public`，本地目标固定为 `u_gateway_local`。公网端口由外部隧道决定：

- Cloudflare 命名隧道通常使用 443，也可以按 Cloudflare 配置使用其他 HTTPS 端口；
- TryCloudflare 使用它分配的随机地址，通常 443；
- frp 由 `customDomains` 和 frps 配置决定，通常 443。

如果修改了内置网关的 `p_gateway`，必须同步修改这些外部隧道的本地目标；Tailscale 由插件自动更新。

## 手机 App

1. 在插件页面设置网关用户名和密码。
2. 扫描任意一个可达的“接入方式”二维码。
3. App 第一次连接时会弹出“网关登录”；输入一次密码。
4. App 把密码保存在 Android Keystore，之后自动认证，不再要求复制。
5. 扫码的入口可达时，App 会从 `/v1/status` 自动登记其他已启用入口。
6. 在机器管理页的“连接入口”里切换；当前入口失败时会自动尝试其他入口。

## 安全边界

- 永久入口 `/dsh/p/<secret>/` 是 bearer 凭据；网关密码是独立的一层。helper 的状态、token 和事件流还要求配对密钥，网关不会替客户端注入这个密钥。
- 即使链接泄露，没有网关密码也进不了 DSH；即使密码泄露，没有永久链接或配对密钥也拿不到 helper 的状态和 token，没有 DSH token 也进不了具体实例。
- 网关只监听回环地址；DSH 和 helper 也只监听回环地址。设置页会检测 DSH 是否误绑到非回环地址。
- 网关不记录访问日志，避免 `/dsh/p/<secret>/` 和 `?token=` 进入日志；但 Cloudflare、frp 等上游可能记录，需自行配置。
- 无凭据访问 `u_gateway_health` 必须是 401；返回 200 表示认证漏配，插件会禁用入口。
- 密码只能由服务器本机设置；公网入口只能查看状态，不能改密码。
- 密码尝试、限速、熔断和无关请求会写入 `security.*` 事件；Android App 在后台通知服务运行时会及时提醒，设置页显示最近 24 小时的告警横幅。
- 设置页提供“立即更换永久入口”，让旧链接和旧二维码立即失效；它不改变域名、网关密码或已有 DSH 会话。
- 终端权限很大；建议 DSH 使用受限用户/容器，并尽量不把终端暴露给不信任的人。
- 带宽型 DDoS 需要隧道提供方或运营商处理，插件只能做应用层限速和熔断。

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
| 出现 helper 的 `unknown path` | 入口没有指向网关；改回 `u_gateway_local` |
| 出现 429 | 密码尝试被锁定或请求被限速；等待 `Retry-After`，或在本机重启网关解除锁定 |
| 出现 421 | 公网 Host 与插件登记的地址不一致，或代理头与回环 Host 冲突；检查公网地址和隧道配置 |
| 出现 503 且设置页显示熔断 | 大量请求触发了临时熔断；等待冷却，检查公网暴露和上游防护 |
