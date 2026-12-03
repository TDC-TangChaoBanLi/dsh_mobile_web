# 当前架构

## 目标与边界

DSH Mobile 把一台机器上的 DSH 实例发布到同一个 Tailscale tailnet（私有网络），让手机浏览器和 Android App 访问。设计边界如下：

- 只使用 tailnet，不使用 Funnel，不把 DSH 暴露到公网。
- App 只读取状态和访问实例，不远程启动 DSH，也不远程执行命令。
- helper 只提供读接口和重定向，没有远程写接口。
- 不修改 DSH 核心；插件通过 DSH 的 Web 服务器路由、连接服务和配置编辑器扩展。
- 每台机器独立工作，机器之间没有依赖。

## 组件与职责

整条链路由 **DSH + 本插件 + Tailscale + App** 组成。一台电脑上通常是 1 个 DSH 实例和 1 个 helper。

| 组件 | 位置 | 职责 |
| --- | --- | --- |
| DSH | 每台机器 | 提供 Web 界面，默认只监听回环地址 |
| 插件 | 每台机器的 DSH 进程内 | 探测 Tailscale、分配端口、写入和撤销 Serve 规则、登记实例、维护 helper、采集事件 |
| helper | 每台机器上的独立 Node 进程 | 脱离 DSH 存活；对外提供状态、token、事件流和永久入口重定向 |
| Tailscale | 每台机器和手机 | 提供加密隧道和 Serve 端口映射 |
| App / 手机浏览器 | 手机 | 读取 helper 状态、打开 DSH Web UI；App 额外提供仪表盘与通知 |

```mermaid
flowchart LR
    subgraph Phone["手机（同一 Tailscale 账号）"]
        B["手机浏览器"]
        A["DSH Mobile App"]
        T["Tailscale 客户端"]
    end
    subgraph Host["每台机器"]
        D["DSH 实例<br/>仅监听回环地址"]
        P["DSH 插件"]
        H["helper<br/>仅监听回环地址"]
        S["Tailscale Serve<br/>HTTPS 端口映射"]
        P --> S
        P --> H
        S --> D
        H --> D
    end
    B --> T
    A --> T
    T -- "加密隧道" --> S
    T -- "加密隧道" --> H
```

## 四个端口

一个 DSH 实例配一个 helper 时，整条链路有四个关键端口：

| 端口 | 默认值 | 监听位置 | 手机能否直接访问 |
| --- | --- | --- | --- |
| DSH 本地端口 `p_dsh` | 3080 | 电脑回环地址 | 否 |
| helper 本地端口 `p_helper_http` | 39765 | 电脑回环地址 | 否 |
| 实例 HTTPS 端口（映射后）`p_instance` | 8443 | Tailscale Serve | 是 |
| helper HTTPS 端口（映射后）`p_helper_https` | 443 | Tailscale Serve | 是 |

两个本地端口只在本机监听；两个 HTTPS 端口是映射后的端口，手机直接访问，必须不同。增加 DSH 实例时，helper 仍然只有一个，实例 HTTPS 端口按实例增加。

## 端口与 Serve 映射

DSH 默认只监听回环地址。插件读取 DSH 的实际监听端口，记作 `p_dsh`，再为 helper 和每个实例分配独立的 HTTPS 端口：

- helper 的回环 HTTP 端口记作 `p_helper_http`，优先使用上次保存的值（初始为 `39765`）。如果该端口被占用，helper 自己改绑操作系统分配的空闲端口，并把实际端口写入 `helper.json`；多个 DSH 实例共享同一状态目录时，启动过程由 `locks/helper.lock` 串行化，后启动的实例直接复用已经运行的 helper。
- helper 对外的 HTTPS 端口记作 `p_helper_https`。
- 每个实例对外的 HTTPS 端口记作 `p_instance`。

候选端口按固定顺序选择：

- helper 候选序列 `C_helper = (443, 8443, 10000)`。
- 实例候选序列 `C_instance = (8443, 10000, 20000, 20001, …, 20100)`。
- 选择规则是 `p = min{ c ∈ C | c ∉ O 且 c ∉ A }`，其中 `C` 是候选序列，`O` 是当前 Tailscale Serve 已占用的端口集合，`A` 是本次对账中已经分配出去的端口集合，`min` 表示按候选序列的先后取第一个满足条件者，而不是按数值取最小。
- 已保存的端口 `s` 如果合法且没有在本次对账中重复分配，会优先复用；如果 `s` 上已有别人的 Serve 规则，插件会换到下一个空闲端口，绝不覆盖外部规则。

映射关系为：

```text
https://<tailnet-host>:<p_helper_https>/  ->  http://127.0.0.1:<p_helper_http>/
https://<tailnet-host>:<p_instance>/      ->  http://127.0.0.1:<p_dsh>/
```

插件写入规则时使用等价命令：

```text
tailscale serve --bg --https=<p> http://127.0.0.1:<target>
```

插件不会执行 `tailscale serve reset`，只删除自己记录过、且目标仍然匹配的规则。外部规则和别的 DSH 实例的规则不会被误删。

## DSH 端口与插件跟随

DSH Web 的默认监听端口是 `3080`。如果这个端口已被占用，DSH 启动会因 `EADDRINUSE` 失败，**不会自动切换到下一个端口**。需要换端口时，显式传入：

```bash
dsh --profile web --port 0
```

`--port 0` 让操作系统选择一个空闲端口；也可以指定一个确定的空闲端口。插件读取的是 `ctx.webServer.port`，也就是实际绑定后的端口，而不是假设 3080。

插件按以下方式跟随端口：

- 每个实例的心跳记录包含 `dshPort`，默认每 10 秒更新一次；
- Serve 对账默认每 30 秒执行一次，DSH 启动时也会立即执行；
- 对账时如果发现实例的 `dshPort` 变化，会把对应 HTTPS 端口的代理目标改成新端口；
- helper 的 HTTPS 端口保持不变时，永久入口和二维码继续可用；
- 如果 helper 的 HTTPS 端口因冲突必须变化，旧二维码和旧永久入口会失效，需要重新配对。
- 如果只是实例的 HTTPS 端口变化，旧直达链接会失效，但永久入口和二维码仍然可用；helper 会跳转到新的实例地址。

手动设置 `tailscaleBin` 只决定插件调用哪个 `tailscale` 可执行文件，不改变、也不固定任何端口。端口仍由 DSH 实际监听端口和插件自动分配逻辑决定。

## Host 与 Origin 信任

Tailscale Serve 会保留原始 `Host` 请求头。DSH 0.2.2 的 Host/Origin 信任墙只接受回环地址、监听地址本身，或 `connection.trustedHosts` 中声明的 authority。因此直接访问 `https://<tailnet-host>:<端口>` 时，DSH 可能返回 403。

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

这个标识在 profile 和工作目录不变时保持稳定，因此 DSH 重启后会复用同一个实例记录和同一个 HTTPS 端口。

每个实例使用独立端口，而不是同一端口下的路径前缀。原因是 DSH 的浏览器 cookie 按 `host:port` 绑定，独立端口天然隔离不同实例的会话。

插件只能为安装了本插件的实例生成 token 链接。未安装插件的其他 DSH 进程可以被发现并显示为“未安装插件”，但不能生成访问链接。

## 状态目录

默认状态目录是 `~/.dsh-mobile-remote`，可用环境变量 `DSH_MOBILE_STATE_DIR` 或插件配置 `stateDirectory` 覆盖。

```text
config.json         机器 id、配对密钥、名称、端口、实例名称、心跳设置
instances/<id>.json 每个 DSH 进程的心跳、端口、token URL、会话指标
serve.json          本插件拥有的 Serve 映射
events.jsonl        会话完成/异常/等待用户、实例上下线、helper 启动等事件
helper.json         helper 进程号、回环端口、版本、启动时间
helper.log          helper 日志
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
- `helper.started`：helper 启动。

通知开启且 App 在前台或后台服务运行时，App 进程内为每台机器保持一条 SSE 订阅（代码中的 `EventStream`），前台界面和后台服务共用这一份订阅。事件按 id 去重，事件游标持久化，重连时从游标之后补发，避免重复通知和漏通知。

App 退到后台时启动前台服务（`NotificationWatchService`，Android 14 起类型为 `specialUse`），通知栏显示一条低优先级常驻通知。这个服务不改变事件处理逻辑，只防止 App 进程被系统冻结。helper 每 15 秒发送一次 SSE 心跳，客户端 120 秒收不到任何数据就主动重连。

App 对 `session.waiting` 按原因显示不同标题，并可在设置中单独关闭“等待你处理时提醒”。授权等待只在会话的 approval policy 为 `ask` 时出现；`never` 会直接拒绝请求，不产生等待。

WorkManager 每 15 分钟轮询一次 `/v1/events`，作为前台服务无法运行时的兜底。周期任务的最小间隔由系统决定，而且会被 Doze 和 App Standby 继续延迟，所以它的延迟不能用来判断通知链路是否正常。

不引入 FCM 或手机厂商推送：FCM 依赖 Google Play 服务和 Google 网络，厂商推送需要开发者账号、应用上架和各家 SDK，两者都会把事件送出 tailnet，突破“只走 tailnet、插件只读”的边界。因此后台及时通知的代价是通知栏有一条低优先级常驻通知。

息屏较久进入 Doze 后，系统可能限制网络访问。App 设置页提供“允许后台运行”入口，引导用户忽略电池优化；国产系统还需要用户手动允许自启动和后台运行。系统恢复网络后，事件按游标补发，不会丢失。

## 降级方式

以下情况插件会明确报告，而不是假装成功：

- 没有安装 Tailscale，或 Tailscale 未登录。
- 当前用户不是 Tailscale 操作员，无法写入 Serve 规则。
- Tailscale HTTPS 未启用或证书未签发。
- 容器或 WSL 中无法操作宿主机的 Tailscale。
- helper 未运行，或端口被占用。
- DSH 版本不满足插件的 `engines.dsh` 范围。

页面会显示具体原因和可执行的下一步。没有 Tailscale 或没有权限时，插件只展示信息，不修改系统规则。
