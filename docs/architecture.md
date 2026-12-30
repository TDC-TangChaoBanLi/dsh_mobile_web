# 当前架构

## 目标与边界

DSH Mobile 把一台机器上的 DSH 实例发布给手机浏览器和 Android App。默认通过 Tailscale 内网访问，也可以把同一个本地内置网关指向 Tailscale Funnel、Cloudflare Tunnel、TryCloudflare 或 frp。

边界：

- DSH 和网关只监听回环地址；helper 内置于网关，不再单独监听端口；公网只能经过内置网关。
- 网关默认要求 Basic Auth；密码由用户设置，App 首次输入一次后加密保存。
- 网关未运行、未设置密码或无凭据访问仍返回 200 时，公共入口默认禁用。
- 不修改 DSH 核心；插件通过 DSH 的 Web 服务器路由、连接服务和配置编辑器扩展。
- 每台机器独立工作，机器之间没有依赖。

## 组件与职责

| 组件 | 位置 | 职责 |
| --- | --- | --- |
| DSH | 每台机器 | 提供 Web 界面，默认只监听回环地址 |
| 插件 | 每台机器的 DSH 进程内 | 分配实例路径、生成 gateway.json、写 Tailscale 规则、登记/固定实例、采集事件 |
| 网关 + 内置 helper | 每台机器上的独立 Node 进程 | 在 `dsh web` 下脱离 DSH 存活，在 DSH Desktop 下随 DSH 退出；执行 Basic Auth、路径转发，并提供状态、token、事件流和永久入口重定向 |
|内置网关 | 每台机器 | 唯一对外入口；Basic Auth、`/dsh/vN` 路径、WebSocket/SSE 转发 |
| Tailscale / 隧道 | 每台机器和手机 | 提供公网或 tailnet 的传输层 |
| App / 手机浏览器 | 手机 | 读取 helper 状态、打开 DSH Web UI；App 额外提供仪表盘、多入口切换与通知 |

```mermaid
flowchart LR
    subgraph Phone["手机"]
        B["手机浏览器"]
        A["DSH Mobile App"]
    end
    subgraph Host["每台机器"]
        G["内置网关<br/>127.0.0.1:39770"]
        D["DSH 实例<br/>仅监听回环地址"]
        P["DSH 插件"]
        T["Tailscale / 公网隧道"]
        P --> G
        P --> H
        G --> D
        G --> H
    end
    B --> T
    A --> T
    T -- "HTTPS" --> G
```

## 端口与路径

| 名称 | 默认值 | 监听位置 | 手机能否直接访问 |
| --- | --- | --- | --- |
| `p_dsh` | 3080 | 电脑回环地址 | 否 |
| `p_gateway` | 39770 | 电脑回环地址 | 否 |
| `p_public` | 由入口决定 | Tailscale/Cloudflare/frp | 是 |

完整名称和公式见 [端口与地址名称](ports-and-urls.md)。

路径约定：

```text
https://<入口>/dsh/v1/        -> DSH 实例 1
https://<入口>/dsh/p/...   -> helper
https://<入口>/dsh/v2/        -> DSH 实例 2
```

- `vN` 由 `settings.instancePaths` 持久化；第一个实例固定 `v1`。
- helper 固定在 `/dsh/p`，不提供配置项。
- 内置网关先匹配 `/dsh/p/*`，再匹配 `/dsh/vN/*`。
- 内置网关对实例路径去掉 `/dsh/vN` 前缀，DSH 仍按根路径运行；对 helper 不剥前缀，helper 自己按 `/dsh/p` 处理。

## 网关认证

-内置网关 使用 Basic Auth；用户名默认 `dsh`，密码由用户在服务器本机设置。
- 插件只保存 scrypt 哈希，不保存明文；新密码至少 12 个字符。
- App 通过 `Authorization: Basic` 访问网关；helper 额外使用 `X-DSH-Mobile-Secret`，因为 `Authorization` 已被网关占用。网关不会替客户端注入这个头，只有持有配对密钥的客户端能使用 helper API。
-内置网关在转发给 DSH 前删除 `Authorization` 和 `X-DSH-Mobile-Secret`，并加上 `x-dsh-mobile-via-gateway: 1`；DSH 看不到网关密码，插件 API 也能据此禁止公网修改密码和清理。
- 无凭据访问 `__dsh_gateway/healthz` 必须是 `401`；如果返回 `200`，插件判定认证漏配并禁用入口。这个探针不会和 DSH 自身的 401 混淆。
- 网关执行 Host 校验、密码尝试锁定、令牌桶限速、并发上限和熔断；默认参数是隐藏配置，见 [公网暴露安全说明](public-exposure-security.md)。
- 安全事件写入 `events.jsonl`，helper 通过 SSE 广播，App 显示系统通知。改密码会关闭现有网关连接；换配对密钥会关闭 helper SSE 订阅。

## DSH 端口与插件跟随

DSH Web 默认监听 `3080`。如果端口已被占用，DSH 启动会因 `EADDRINUSE` 失败，不会自动切换；需要换端口时显式传入 `--port`。

插件读取 `ctx.webServer.port`，把当前实例的端口写进 gateway.json 的 `/dsh/vN` 目标。实例端口变化后，插件重新生成 gateway.json 并 reload。外部隧道（cloudflared/frpc）只需要指向 `u_gateway_local`，不需要跟着 DSH 端口变化。

DSH Desktop 运行在 Electron 下。插件启动的网关与当前 DSH 进程绑定：DSH 退出或自动更新时，网关随父进程退出，避免桌面程序文件被占用导致更新无法安装；重新打开 DSH Desktop 后网关自动恢复。普通 `dsh web` 下网关仍独立存活，DSH 重启后永久入口继续可用。

## Host 与 Origin 信任

Tailscale Serve 会保留原始 `Host` 请求头。DSH 的 Host/Origin 信任墙只接受回环地址、监听地址本身，或 `connection.trustedHosts` 中声明的 authority。因此直接访问 `https://<tailnet-host>:<端口>` 时，DSH 可能返回 403。

插件在首次启动时通过 DSH 的 `configEditor` 把当前 tailnet 域名写入当前 profile 的 `connection.trustedHosts`。写入的是不带端口的条目，例如：

```text
<tailnet-host>
```

不带端口的条目匹配该主机的任意端口，所以后续 Serve 端口变化不需要再改配置。设置插件行的 `autoTrustHost: false` 可以关闭自动写入；页面保留重试按钮和手动命令。

区分两种拒绝：

- `403` 表示 Host 不在信任列表，请求没有进入 DSH 的浏览器认证。
- `401` 表示 Host 已通过，但缺少有效 token 或 cookie。

## 多实例

插件用实例标识区分同一台机器上的多个 DSH 进程：

```text
id = H(profile ‖ 0x00 ‖ realpath(cwd))[0, 12]
```

其中：

- `H` 是 SHA-256 哈希函数。
- `profile` 是 DSH profile 名称。
- `‖` 表示字符串拼接。
- `0x00` 是一个空字符，用作分隔符，避免 profile 和目录拼接后产生歧义。
- `realpath(cwd)` 是 DSH 当前工作目录的真实路径。
- `[0, 12]` 表示取哈希结果十六进制表示的前 12 个字符。

这个标识在 profile 和工作目录不变时保持稳定，因此 DSH 重启后会复用同一个实例记录和同一个 `/dsh/vN` 路径。

每个实例使用独立路径，而不是独立公网端口。内置网关在转发前去掉 `/dsh/vN`，DSH 仍按根路径运行；不同实例的 cookie 由各自的路径/实例会话隔离，公网入口只占一个端口。

插件只能为安装了本插件的实例生成 token 链接。未安装插件的其他 DSH 进程可以被发现并显示为“未安装插件”，但不能生成访问链接。

## 状态目录

默认状态目录是 `~/.dsh-mobile-remote`，可用环境变量 `DSH_MOBILE_STATE_DIR` 或插件配置 `stateDirectory` 覆盖。

```text
config.json         机器 id、配对密钥、名称、实例名称、网关、接入方式、实例路径、心跳设置
gateway.json         内置网关读取的配置（Basic Auth、隐藏安全参数、允许 Host、固定实例路径）
gateway-status.json  网关安全状态（锁定、熔断、并发、拒绝计数；不含凭据和 IP）
gateway.pid          内置网关进程号、端口和启动时间
gateway.log          内置网关日志
instances/<id>.json 每个 DSH 进程的心跳、端口、路径、token URL、各入口地址、会话指标
serve.json          本插件拥有的 Tailscale 网关规则
events.jsonl        会话完成/异常/等待用户、实例上下线、helper 启动和安全事件
autostart.json      自启记录
locks/              跨进程文件锁
```

状态目录权限为 `0700`，`config.json` 和实例记录以原子方式写入。插件按当前进程的 `HOME` 计算默认状态目录，因此容器内 DSH（`HOME` 不同）不会被宿主机插件读写。

## 事件与通知

插件把事件追加到 `events.jsonl`，helper 读取并广播。事件类型包括：

- `session.completed`：一次会话正常结束。
- `session.anomaly`：会话异常结束。
- `session.waiting`：会话暂停等待用户处理，`reason` 为 `question`（回答问题）、`plan`（审阅计划）或 `approval`（授权确认）。
- `instance.online` / `instance.offline`：实例上下线。
- `gateway.started`：网关（含 helper）启动；
- `instance.removed`：未固定实例停止后被清理；
- `security.auth_attack`：密码尝试达到阈值；
- `security.overload` / `security.rate_limited`：限速或熔断；
- `security.scan`：大量无关请求或扫描；
- `security.secret_rotated` / `security.password_changed`：永久入口或密码变更。

通知开启且 App 在前台或后台服务运行时，App 进程内为每台机器保持一条 SSE 订阅（代码中的 `EventStream`），前台界面和后台服务共用这一份订阅。事件按 id 去重，事件游标持久化，重连时从游标之后补发，避免重复通知和漏通知。

App 退到后台时启动前台服务（`NotificationWatchService`，Android 14 起类型为 `specialUse`），通知栏显示一条低优先级常驻通知。这个服务不改变事件处理逻辑，只防止 App 进程被系统冻结。helper 每 15 秒发送一次 SSE 心跳，客户端 120 秒收不到任何数据就主动重连。

App 对 `session.waiting` 按原因显示不同标题，并可在设置中单独关闭“等待你处理时提醒”。授权等待只在会话的 approval policy 为 `ask` 时出现；`never` 会直接拒绝请求，不产生等待。

WorkManager 每 15 分钟轮询一次 `/v1/events`，作为前台服务无法运行时的兜底。周期任务的最小间隔由系统决定，而且会被 Doze 和 App Standby 继续延迟，所以它的延迟不能用来判断通知链路是否正常。

不引入 FCM 或手机厂商推送：FCM 依赖 Google Play 服务和 Google 网络，厂商推送需要开发者账号、应用上架和各家 SDK，两者都会把事件送出 tailnet，突破“只走 tailnet、插件只读”的边界。因此后台及时通知的代价是通知栏有一条低优先级常驻通知。

息屏较久进入 Doze 后，系统可能限制网络访问。App 设置页提供“允许后台运行”入口，引导用户忽略电池优化；国产系统还需要用户手动允许自启动和后台运行。系统恢复网络后，事件按游标补发，不会丢失。

## 降级方式

以下情况插件会明确报告，而不是假装成功：

- 内置网关进程未启动，或认证未配置。
- 网关未设置密码，或无凭据访问返回 200（认证漏配）。
- 没有安装 Tailscale，或 Tailscale 未登录（只影响 Tailscale 入口）。
- 当前用户不是 Tailscale 操作员，无法写入 Serve 规则。
- Tailscale HTTPS 未启用或证书未签发。
- 容器或 WSL 中无法操作宿主机的 Tailscale；此时需要用户在宿主机手动把 Serve/Funnel 指向 `u_gateway_local`。
- 网关未运行，或端口被占用。
- DSH 版本不满足插件的 `engines.dsh` 范围。

页面会显示具体原因和可执行的下一步。网关未就绪时，插件会移除自己写入的 Tailscale 网关规则，所有公共入口默认不可用；不会绕过网关直连 DSH。
