# 访问链接、token 与安全

## 结论

DSH 每次启动都会生成新的进程 token，但插件**没有把 token 固定下来**。插件固定的是每台机器自己的 32 字节配对密钥，也就是永久链接路径里的那一段。永久链接本身不包含 DSH token；它由 helper 在每次被访问时读取当前实例记录，再 302 到当时有效的 token URL。

App 也不需要 helper 主动推送 token。helper 已经提供按需读取的 token 接口，App 在打开实例前拉取一次即可；token 不写入磁盘，泄露面比推送更小。

公网入口还会经过 内置网关的 Basic Auth。网关密码由用户在服务器本机设置，App 首次添加设备时输入一次并加密保存；永久入口泄露但网关密码没有泄露时，仍然进不了 DSH。helper 的状态、token 和事件流还要求机器配对密钥，不能只凭网关密码读取。

## 两种链接

| 链接 | 形态 | 是否含 token | 生命周期 | 用途 |
| --- | --- | --- | --- | --- |
| 直达链接 | `https://<入口>/dsh/v1/?token=<token>` | 是 | 随 DSH 进程 token 变化；DSH 重启后旧链接失效 | 临时打开、helper 未运行时的降级手段 |
| 永久入口 | `https://<入口>/dsh/p/<secret>/` | 否 | 只要入口域名、helper 路径和配对密钥不变就可用 | 书签、主屏幕、二维码、App 配对 |

指定实例时，永久入口是：

```text
https://<入口>/dsh/p/<secret>/i/<instance-id>
```

不指定实例时，helper 依次选择：

1. `config.json` 中记录的默认实例；
2. 当前在线的实例；
3. 第一条实例记录。

## DSH token 的生命周期

DSH 的浏览器认证由认证组件提供：较早版本在 `@deepseek-ai/dsh-client-connection` 中，DSH 0.3 起默认 Token 认证在 `@deepseek-ai/dsh-host-authentication-token` 中，二维码和配对登录由远程连接组件提供。每个 DSH 进程启动时生成一个随机的 launch token：

```text
token = Base64URL(R)
```

其中 `R` 是 32 个随机字节，`Base64URL` 是 URL 安全的 Base64 编码。32 字节等于 256 位，因此 token 有 `2^256` 种可能取值。

DSH 启动时打印的地址形如：

```text
http://127.0.0.1:<port>/?token=<token>
```

浏览器访问 `GET /?token=<token>` 时，DSH 会：

1. 检查 `Host` 是否在信任范围内；
2. 比较 query 中的 token 与当前进程的 launch token；
3. 为该 `host:port` 签发一个带签名、`HttpOnly`、`SameSite=Strict` 的 cookie；
4. 303 重定向到 `./`，也就是干净的页面地址。

cookie 的有效期默认 30 天：较早版本由 `connection.cookieMaxAgeDays` 控制，DSH 0.3 起由 Token 认证组件的 `cookieMaxAgeDays` 控制。cookie 的 audience 是当前访问的 `host:port`，所以不同实例的端口必须不同，否则会话会串。

token 本身不绑定 authority。插件把 DSH 在回环地址上的 token URL 改写成 tailnet 地址，仍然能被 DSH 接受；真正绑定 authority 的是随后签发的 cookie。

## 永久链接如何跟随 token

插件启动后，会为每个 DSH 进程写一条实例记录，其中包含当前 token URL：

```text
instances/<instance-id>.json
  accessUrl: https://<入口>/dsh/v1/?token=<当前 token>
```

插件按 `settings.heartbeatMs` 周期性刷新这条记录，默认每 10 秒一次。DSH 重启后，新进程生成新 token，下一次心跳会用新 token 覆盖 `accessUrl`。

helper 处理 `/dsh/p/<secret>/` 时：

1. 读取 `config.json`，用常数时间比较路径中的 `secret`；
2. 读取 `instances/*.json`，按默认实例或指定实例选出记录；
3. 返回 302，`Location` 指向该记录当前的 `accessUrl`；
4. 响应带 `Referrer-Policy: no-referrer`，避免 secret 通过 referrer 泄漏给 DSH。

因此“永久”指的是**入口地址稳定**，不是 token 固定。它能在 DSH 重启后继续工作，是因为 helper 每次重新查当前 token，而不是因为它保存了一个永不过期的 token。

如果 DSH 刚重启、心跳还没刷新，永久链接可能短暂跳到旧 token，DSH 会返回 401。下一次心跳后重新打开即可；App 在 401 时会自动重新取一次 token。

## 插件固定了什么

插件固定的是：

- 机器标识 `machineId`；
- 32 字节配对密钥 `secret`；
- helper 的公开基础路径 `/dsh/p`；
- 实例路径 `v1`、`v2` 等；
- 各接入方式当前配置的公网地址和 Tailscale 端口，直到用户主动修改。

插件不固定、也不长期保存 DSH 的 launch token。`instances/<id>.json` 里确实会短暂保存当前 token URL，但每次心跳都会覆盖；DSH 重启后旧 token 立即失效。

`secret` 的生成方式是：

```text
secret = Base64URL(randomBytes(32))
```

`secret` 有 `2^256` 种可能取值，暴力猜测不可行。它相当于一把“永久钥匙”：拿到永久链接的人在 tailnet 内可以直接换到当前 token。因此永久链接应当按密码对待。

## App 如何取得 token

helper 提供两个按需读取的接口：

| 接口 | 返回 | 用途 |
| --- | --- | --- |
| `GET /dsh/p/v1/status` | 机器、实例列表、每个实例的 `accessUrl` 和 `permanentUrl` | 仪表盘刷新 |
| `GET /dsh/p/v1/instances/<id>/token` | `{ "v": 1, "url": "<当前 token URL>" }` | 打开实例前取最新 token |

两个接口都要求机器密钥。通过 内置网关时 `Authorization` 已被 Basic Auth 占用，所以使用：

```text
X-DSH-Mobile-Secret: <secret>
```

网关不会替客户端注入这个头；只有持有配对密钥的 App 或永久入口能使用 helper API。本地直连 helper 的兼容路径仍接受 `Authorization: Bearer <secret>`。

App 的行为：

1. 打开实例前调用 `/dsh/p/v1/instances/<id>/token`；
2. 拿到 URL 后交给 WebView；
3. WebView 访问后 DSH 签发 30 天 cookie；
4. 如果 WebView 收到 401，App 重新取 token 并重载，最多自动重试两次；
5. token 只放在内存和 WebView 的会话里，不写入 App 的持久化状态。

`/dsh/p/v1/status` 仍然保留，因为仪表盘需要实例列表、在线状态和会话指标。

## 为什么不做 token 推送

“让 helper 每次把变化的 token 推到手机”在技术上可以做，例如在 `/v1/stream` 事件流里增加 `instance.token` 事件。但不建议这样做：

- App 在后台并不需要 token；只有用户打开实例时才需要。按需拉取已经足够。
- 把 token 推送出去要求 App 维持长连接或后台任务，增加耗电和国产 ROM 杀后台后的不一致；当前的长连接只承载会话事件通知，不承载 token。
- token 是凭据。推送会把凭据送到更多地方（通知、日志、内存缓存），泄露面比“用时才取”更大。
- 推送到的 token 也可能马上过期；按需拉取天然总是最新的。

因此当前设计是**拉取而不是推送**。如果以后确实需要“token 变化时刷新界面”，可以让 App 在收到实例事件或回到前台时重新调用 token 接口，而不是让 helper 主动把 token 发出去。

## 安全边界

### 信任边界

系统使用三层边界：

1. **内置网关 Basic Auth**：所有入口都经过网关，没有用户名和密码不能到达 DSH/helper。
2. **机器配对密钥**：helper 的状态、token 和事件流要求 `X-DSH-Mobile-Secret`；网关不再代客户端注入。
3. **DSH token + cookie**：进入 DSH 后仍要有效的 launch token 或 cookie。
4. **HTTPS 证书**：Tailscale/Cloudflare/frp 提供的证书必须被手机信任。

Tailscale Serve 仍然只对同一 tailnet 开放；Funnel、Cloudflare、frp 是公网入口，但都必须先通过网关密码。网关密码和永久链接是两层独立凭据。

### 永久链接是 bearer 凭据

永久链接把 `secret` 放在 `/dsh/p/` 路径里。拿到完整链接的人仍然需要网关密码，才能通过 helper 换到当前 token；只有网关密码、没有配对密钥的人不能读取 helper 状态或 token。需要按以下方式对待：

- 不要把永久链接发到公开聊天、 issue、日志或截图里。
- 二维码等同于永久链接，不要随意张贴。
- 手机丢失时，先在 Tailscale 管理后台移除该设备，再在插件页面轮换配对密钥；如果怀疑网关密码也泄露，还要在服务器本机更换密码。
- 浏览器书签和历史会保存完整链接；使用设备锁，必要时轮换密钥。

已经做的缓解：

- DSH 和 helper 只监听 `127.0.0.1`，对外只经 内置网关暴露。
- 网关默认要求 Basic Auth；无凭据访问 `/dsh/v1/` 必须是 401。
- 除 `/healthz` 外，helper 的 API 都要求机器密钥；通过网关时用 `X-DSH-Mobile-Secret`。
- 永久链接的 302 响应带 `Referrer-Policy: no-referrer`。
- 插件日志会把 `/dsh/p/<secret>/` 替换成脱敏形式。
- 状态目录权限 `0700`，状态文件权限 `0600`。
- App 用 Android Keystore 的 AES-GCM 加密保存机器密钥，放在 `noBackupFilesDir`；卸载 App 即清除。

### token 与 cookie

- launch token 只在一个 DSH 进程生命周期内有效；重启即换新。
- 浏览器 cookie 默认 30 天；cookie 是带签名的 `HttpOnly` cookie，JavaScript 读不到。
- 在 内置网关后面，DSH 看到的是回环 HTTP，因此签发的 cookie 不带 `Secure` 标记；浏览器到网关这一段仍然是 HTTPS，回环这一段不出机器。
- 如果 DSH 自己直接监听 HTTPS，cookie 会带 `Secure`。

### 轮换永久入口

设置页的“立即更换永久入口”会重新生成 32 字节配对密钥，永久入口立即变成新的 `/dsh/p/<新密钥>/`，旧链接、旧二维码和旧 App 配对全部失效。它不改变公网域名、网关密码和已有 DSH 会话；如果攻击者已经进入 DSH，还需要更换网关密码并重启 DSH。

### 轮换与失效

| 操作 | 永久链接 | 直达链接 | App 配对 |
| --- | --- | --- | --- |
| DSH 重启 | 下一次心跳后继续可用 | 旧链接失效 | 不受影响 |
| 轮换配对密钥 | 旧链接立即失效 | 不受影响 | 需要重新扫码 |
| helper 本地端口变化 | 不受影响 | 不受影响 | 不受影响 |
| 入口域名或端口变化 | 旧链接失效，需要重新扫码 | 不受影响 | 需要重新配对 |
| 内置网关端口变化 | 不受影响，但外部隧道要同步改目标 | 不受影响 | 外部隧道改好后不受影响 |
| helper 停止 | 连接失败或 503 | 不受影响 | 仪表盘不可达 |
| 实例离线 | 503 或跳到其他实例 | 可能仍能打开旧进程 | 状态显示离线 |

轮换密钥后，旧二维码、旧书签、旧分享链接全部失效。这是密钥泄露或手机丢失时的正确操作。

## 相关配置

| 配置 | 位置 | 作用 |
| --- | --- | --- |
| cookie 有效期 | 较早版本在 DSH profile 的 `connection` 行（`cookieMaxAgeDays`），DSH 0.3 起在 `authentication-token` 行 | 浏览器 cookie 有效期，默认 30 天 |
| `settings.heartbeatMs` | 插件状态 `config.json` | token URL 刷新间隔，默认 10000 毫秒 |
| `secret` | 插件状态 `config.json` | 永久链接中的配对密钥，可在插件页面轮换 |
| `stateDirectory` / `DSH_MOBILE_STATE_DIR` | 插件配置或环境变量 | 状态目录位置 |
