# AI 开发笔记

本文件记录在本仓库开发时需要知道的当前事实和经验。它面向 AI 编程助手，不面向最终用户。

## 仓库结构

- 根仓库 `dsh_mobile_web` 只放文档、集成脚本和子模块指针。
- `plugins/dsh-mobile-remote/` 是插件子仓库 `dsh_mobile_plugin`。
- `android/` 是 App 子仓库 `dsh_mobile_app`。
- 三个仓库各自提交。只改根仓库不会更新子模块内容；在子仓库提交后，根仓库还要提交新的子模块指针。

修改前先读：

1. 根目录 `AGENTS.md` 和 `README.md`；
2. `docs/README.md`；
3. 插件或 App 子仓库自己的 `AGENTS.md` 和 `README.md`；
4. 相关实现和测试。

## 常用命令

```bash
# 插件单元测试（106 项）
tools/verify-plugin.sh

# 隔离 DSH：临时 DSH_HOME，端口 3901
tools/test-profile.sh

# App 单元测试与构建
cd android && ./kotlin test && ./kotlin build

# release 构建与签名
cd android && ./kotlin build -v release
cd .. && tools/sign-android.sh
```

没有全局 pnpm 时：

```bash
npm install --prefix .tools pnpm@10
export PATH="$PWD/.tools/node_modules/.bin:$PATH"
```

App 构建需要 `android/local.properties`：

```properties
sdk.dir=~/project/android-sdk
```

`local.properties` 和 `keystore/` 已被 gitignore，不要提交。

## DSH 事实

### 插件形态

- 插件是 bundle：`package.json` 声明 `dsh.bundle.patch`，patch 里插入 Host 行。
- 浏览器端模块通过 `dsh.client` 声明，用 `window.__ModuleLoader__.load` 工厂加载。
- `engines.dsh` 决定兼容范围；安装和启动都会检查。
- 安装用 `dsh plugin --profile <name> add <spec>`，spec 可以是本地目录、npm 包、tarball 或 Git 地址。
- Git 安装受支持，但 pnpm 拉取的是源码；如果包有 `prepare` 脚本，pnpm 10 及以上需要 `allowBuilds` 授权。当前插件没有构建步骤。
- Git 安装可以不带提交号，默认跟随仓库默认分支；需要可复现时再自行固定提交，未固定的安装不会被 DSH 标记为可更新。
- DSH 插件管理器从 DSH 进程的 PATH 调用 `pnpm`，不会继承某个终端的临时 PATH；`.tools` 本地 pnpm 只适合从同一 shell 启动的 `dsh web`。Desktop 和已运行的 DSH 需要全局 pnpm 或 `pnpmCommand` 绝对路径，否则会报 `spawn pnpm ENOENT`。

### Host/Origin 信任

- Tailscale Serve 保留原始 `Host`。
- DSH 只接受回环、监听地址或 `connection.trustedHosts` 中的 authority。
- 不带端口的 entry 匹配任意端口。
- 插件通过 `configEditor` 写 profile 的 `connection` 行；写入后重启 DSH 不需要再加 `--trusted-host`。
- 403 是 Host 被拒绝；401 是 Host 已通过但未认证。排障时先区分这两个状态。

### token

- 每个 DSH 进程启动时生成新的 launch token，32 字节随机值，Base64URL 编码。
- 当前 DSH 已没有 `ctx.connection.authenticatedUrl`；插件触发 `webserver/entry-url(baseUrl, entries)` 事件（把 WebServer 作为 thisArg），挑选与基地址同 origin、同路径且恰好带一个 token 的入口；旧版 DSH 才直接调用 `authenticatedUrl`。
- token 不绑定 authority；DSH 在 `GET /?token=...` 时检查 Host 和 token，然后为 `host:port` 签发带签名的 `HttpOnly` cookie，并 303 到 `./`。
- cookie 默认 30 天，由 `authentication-token` 行的 `cookieMaxAgeDays` 控制。
- 因此插件可以把回环 token URL 改写成 tailnet 地址，不需要重启 DSH。
- 插件不固定 token；固定的是机器配对密钥 `secret`。永久链接由 helper 在请求时读取当前 `accessUrl` 再 302。
- helper 已有 `/v1/instances/:id/token` 返回当前 token URL；App 在打开实例前调用它，不要新增推送 token 的机制。

### 插件 API

- 当前 DSH 的 WebServer 路由默认要求认证，注册时写 `auth: 'required'`；处理函数会收到已认证的 Peer，插件路由只允许 `principal.kind === 'owner'`。
- 当前 DSH 已没有 `connection.requestRejection`；Host 信任检查改为触发 `webserver/authorize` 事件并传 `anonymous` 策略，旧版 DSH 才调用 `requestRejection`；插件设置页路由在旧版不传 Peer，继续走 `requestRejection`。
- 顶部“接入状态”的必需原因必须覆盖已固定实例没有访问链接的情况；实例卡片的链接状态使用“链接已就绪”“链接未生成”“链接生成失败”，不要用“映射异常”。
- `ctx.webServer.port` 是 DSH 实际监听端口。
- `ctx.get('configEditor')` 用于持久化配置；没有时要在页面提供手动降级。
- 单端口网关配置保存在 `config.json` 的 `settings.gateway`；实例路径在 `settings.instancePaths`；接入方式在 `settings.routes`。
- 插件页面用 `fetch('/dsh-mobile/api/state')` 和 `/dsh-mobile/api/action`，依赖 DSH 的 cookie 认证。

### 单端口网关

- 所有公网入口只指向 `127.0.0.1:39770` 的内置网关；DSH/helper 只监听回环地址。
- 路径：`/dsh/v1` 是第一个实例，`/dsh/p` 是 helper；实例按 `v1`、`v2` 持久化。helper 路径是常量，不提供配置项。
- 内置网关先匹配 `/dsh/p/*`，再匹配 `/dsh/vN/*`；实例路径去掉 `/dsh/vN` 前缀，helper 不剥前缀，由 helper 按常量 `/dsh/p` 自己处理。
- 网关 Basic Auth 占用 `Authorization`，所以 helper 通过网关时用 `X-DSH-Mobile-Secret`。网关**不会**替客户端注入配对密钥：helper 自己校验该头；网关转发给 DSH 前删除 `Authorization` 和 `X-DSH-Mobile-Secret`，并加上 `x-dsh-mobile-via-gateway: 1`。
- 无凭据访问 `/dsh/v1/` 必须是 401；返回 200 表示认证漏配，插件应禁用公共入口。
- 隐藏安全参数在 `settings.gateway.security`，不在设置页提供输入；默认密码失败 3 次锁定、60 请求/秒、32 并发、120 次拒绝触发熔断。
- 网关直接写 `security.*` 事件到 `events.jsonl`，helper 通过 SSE 广播；不要新增独立的轮询进程，否则多个 DSH 实例会重复通知。
- 网关写 `gateway-status.json`，插件 `snapshot` 读取后交给设置页。
- `x-dsh-mobile-via-gateway` 是插件 API 的本机管理员判据：有该头、Host 非回环或来源非回环时，`save-gateway` 和 `cleanup` 返回 403；`regenerate-secret` 仍允许远程执行，作为紧急处置。
- 网关由 `GatewaySupervisor` 作为独立 Node 进程启动和守护；插件写 `gateway.json` 并探测，不依赖外部反向代理。
- 网关主入口判断比较 `process.argv[1]` 与 `import.meta.url` 的真实路径；插件以符号链接（本地 `link` 安装）运行时也能启动。
- 网关版本号 `GATEWAY_VERSION` 变化后，DSH 启动时会替换 `gateway.pid` 中版本不同的旧网关进程。
- DSH Desktop 下网关与当前 DSH 进程绑定：`GatewaySupervisor` 传入父进程号和 IPC 通道，DSH 退出时停止自己启动的网关，网关也会在父进程消失或通道关闭时自行退出，避免占用桌面程序文件而阻塞自动更新。普通 `dsh web` 下网关仍独立存活。

## Android 事实

- App 是 Kotlin Toolchain + Jetpack Compose 单模块应用，包名 `com.dshmobile.app`。
- 版本唯一来源是 `android/androidApp/module.yaml` 的 `versionName` / `versionCode`。
- WebView 访问实例，先向 helper 取 token URL。
- `MachineConfig` 支持多个 `endpoints`；扫码一个入口后从 `/v1/status` 的 `machine.routes` 自动发现其他入口；切换入口不需要重新扫码。
- 网关密码存在 `MachineConfig.authUser/authPassword`（Keystore 加密）；HelperApi 有网关凭据时发送 Basic + `X-DSH-Mobile-Secret`，否则退回 Bearer。App 的这个密码字段只更新本机保存值，不会修改服务器。
- 端口和地址的固定名称见 `ports-and-urls.md`；Tailscale Funnel 只允许 443、8443、10000。
- `PairingLinkCodec` 只接受 `/dsh/p/<secret>/`；`baseUrl` 必须包含 `/dsh/p`。
- WebView 用 `setHttpAuthUsernamePassword` 和 `onReceivedHttpAuthRequest` 处理网关 Basic Auth；真机需验证子资源和 WebSocket。
- DSH 0.2.2 前端产物使用 `Object.hasOwn`（Chrome 93）、`Array.prototype.at`（Chrome 92）和 class static block（Chrome 94）；WebView 低于 94 会白屏。
- DSH 0.2.2 的 portaled 菜单使用 CSS 锚点定位（`anchor-name`、`position-anchor`、`anchor()`），需要 Chrome 125 及以上。低于 125 时页面能打开，但模型、权限、工作区等下拉菜单没有内容。App 用 `WebViewViewportFix.probe` 放置真实锚点和面板探测，失败时显示诊断卡片。
- App 用 `WebView.getCurrentWebViewPackage()` 读取 WebView 版本；版本未知时不阻止加载，交给诊断。
- `WebViewClient.onPageFinished` 后等待 5 秒，用 JS 检查 `#root` 是否为空，并把控制台错误一起展示。
- `AndroidView` 的 `update` 不能拿 `view.url` 和目标 URL 比较。DSH 收到 token 后会 303 到干净地址，`view.url` 会变化，比较会导致重复加载。应只比较“请求加载的地址”。
- 首次 `loadUrl` 必须等 WebView 有正宽高。部分 Android 16 + WebView 158 设备上，0 尺寸时初始化的视口会让 `html/body/#root { height: 100% }` 和 `100vh`/`100dvh` 一直是 0，而 `window.innerHeight` 正常；主框架可以靠像素高度恢复，但菜单和对话框会塌缩。`DshWebView` 在 `addOnLayoutChangeListener` 里调用 `ensureLoaded`，`WebViewViewportFix` 再把样式表里的 `vh`/`dvh`/`vw` 改写成 `--dsh-mobile-vh`/`--dsh-mobile-vw` 像素变量，并监听 `resize`、`orientationchange` 和 `visualViewport.resize`。
- 文档预览的双指缩放分两层：`PinchZoomWebView` 在视图层接管双指手势并吞掉多指事件，防止 Android WebView 把整个页面放大；`DocumentPinchZoom` 注入的页面函数按两指距离比例生成 Ctrl + 滚轮事件，派发给手指位置下的元素，复用 DSH 自己的 `ZoomViewport` 逻辑。不要依赖页面触摸脚本接收双指手势：Android WebView 可能优先把双指手势用于页面缩放，页面脚本不一定收到完整触摸流。
- App 的 `WebView` 关闭页面缩放（`setSupportZoom(false)`），并显式设置 `useWideViewPort = true`、`loadWithOverviewMode = false`，让页面按 `width=device-width` 布局。
- 加载层和 WebView 底色必须使用 `MaterialTheme.colorScheme`，不能写死深色；`DshTheme` 在 Android 12 及以上使用动态取色，系统切换深浅色时要跟着变化。
- 仪表盘进入页面和 App 回到前台时都会立即触发一次状态刷新，之后按 `refreshSeconds` 轮询；`refreshAll` 的 `refreshing` 标记要在 `finally` 里复位，避免取消后一直显示刷新中。
- 实例离线是正常状态：`instance.offline` 不发送通知，只保留 `instance.online` 的上线提醒；仪表盘不再为不可达机器额外显示重复的连接提示卡片，机器卡片自身仍显示状态和错误原因。
- DSH 的下载动作会创建 `blob:` 地址并点击带 `download` 的 `<a>`。`WebView.setDownloadListener` 收不到这种地址；`BlobDownloadBridge` 同时拦截真实点击和程序化 `anchor.click()`，只接管 `blob:`/`data:`，按 256 KiB 分块 Base64 交给 Android。普通 HTTP/HTTPS 仍走 `DownloadManager`。
- 下载桥每次 WebView 创建生成随机令牌，所有 `@JavascriptInterface` 方法都校验；临时文件放在应用外部下载目录；Android 10 及以上用 `MediaStore.Downloads`，Android 8/9 用公共下载目录或应用外部目录。文件名由 `DownloadNames` 清洗，重名在扩展名前追加序号，单文件上限 1 GB。
- 不要在 `DownloadListener` 里处理 `blob:`；它不会触发。也不要一次性把整个文件转成 Base64 字符串，大文件会 OOM。
- xterm 终端用自定义滚动容器和 wheel 事件滚动历史；`TerminalTouchScroll` 在 `[data-sidebar-terminal] .xterm` 上关闭原生触摸平移，把单指纵向位移换算成 `WheelEvent` 派发给 `.xterm-scrollable-element`。手指下滑看更早历史；Android WebView 会对合成 wheel 再做一次方向处理，所以 `deltaY` 直接使用手指位移方向，不能按桌面浏览器的负值写法。不要改 `.xterm` 的输入或双指手势。
- 设置页和 Modal 通过 Portal 挂到 `body`，窄视口下用绝对/固定定位铺满屏幕。布局视口为 0 时容器会得到 0×0，点击看似没反应。`OverlayViewportFix` 只处理 `body` 下包含 `role="dialog"` 的容器：尺寸近 0 时用 `innerWidth/innerHeight` 固定，正常尺寸不改。
- 调试 WebView 时，可以临时在 release 构建中强制调用 `WebView.setWebContentsDebuggingEnabled(true)`，安装后执行 `adb forward tcp:9222 localabstract:webview_devtools_remote_<pid>`，用 `curl http://127.0.0.1:9222/json` 拿页面 URL，用 CDP 的 `Runtime.evaluate` 和 `Page.captureScreenshot` 检查 DOM、CSS 和渲染结果。诊断完要恢复为仅调试版开启。
- 401 时重新取 token 并重载，最多两次；403 提示 trusted-host；TLS 错误提示证书。429 提示限速/锁定，421 提示入口地址不一致。
- 安全事件 `security.*` 由 `NotificationPolicy` 按 `notifySecurity` 开关提醒；后台及时通知仍依赖 SSE 前台服务。
- App 始终提供“在浏览器中打开”兜底；桌面浏览器和 WebView 版本可能不同。
- 调试版 App 开启 `WebView.setWebContentsDebuggingEnabled(true)`，可用 `chrome://inspect` 查看控制台。
- 机器密钥保存在 Android Keystore AES-GCM 加密的 `noBackupFilesDir`；不要持久化 token。
- DSH 会话等待用户的信号有三类：`tool/call` 或 `tool/ptc-dispatch-start` 的 `name` 为 `ask_user_question`（提问）或 `exit_plan_mode`（计划审阅）；`approval/asked`（授权）。插件把它们写成 `session.waiting`，`reason` 分别为 `question`、`plan`、`approval`。
- 读取会话的 approval policy 用 `ctx.get('approval')?.overrideOf(session) ?? config.policy`；`never` 时 `approval/asked` 会立即被拒绝，不能发等待通知。子代理会话（有 `parentSession`）不通知。
- 实例页顶栏用 `InstanceTitle` 同时显示实例名和短主机名。主机名优先取 helper 上报的 `tailnetHost`，其次从 `baseUrl` 提取，最后退回机器显示名；只显示第一段域名，避免过长。
- 实例页 WebView 由 `WebViewCache` 保存：离开页面时 `onPause` 后放入 LRU，返回时 `take` 复用，不重新 `loadUrl`；容量来自 `AppSettings.webViewCacheSize`（0–4，默认 2）。缓存数量和 LRU 顺序由 `LruCache` 负责，纯逻辑有单测。
- 复用 WebView 时必须重新设置 `WebViewClient`、`WebChromeClient` 和 `DownloadListener`，旧闭包引用的是已销毁的 Compose 状态；但 `BlobDownloadBridge` 必须复用同一个实例，页面脚本里的下载令牌才会继续有效。
- 缓存页面销毁时要移除 JS 接口、关闭下载桥、停止加载并 `destroy()`；Activity 销毁时关闭整个缓存，因为 WebView 绑定 Activity context。缓存页面用 `onPause`/`onResume` 保留 DOM，不销毁页面。
- 报错页面（HTTP 错误、TLS 失败、空白、渲染进程退出）不进入缓存：用 `pageBroken` 标记，离开时销毁，下次重新取 token。
- 通知深链不能在 `NavHost` 进入组合前导航。冷启动时 `AppRoot` 会在 `snapshot.loading` 或 `secureError` 阶段提前 return，但此前声明的 `LaunchedEffect` 仍会运行，`NavController` 还没有导航图，`navigate` 会抛异常并让 App 直接退出。深链和配对链接的收集必须放在这些提前 return 之后；自动打开默认实例前还要检查 `deepLinks.replayCache` 和 `pendingPairLink`，避免覆盖通知目标。
- 后台通知分两层：进程级 SSE 长连接负责实时事件；App 退到后台时由 `NotificationWatchService` 前台服务保持进程。Android 14 起前台服务类型必须是 `specialUse`，通知渠道用低优先级。WorkManager 每 15 分钟轮询只是兜底，周期任务会被系统继续延迟，不能当作实时通知。
- 前台服务只能避免进程被冻结，不能解除 Doze 的网络限制；设置页要引导“忽略电池优化”，国产 ROM 还需要自启动和后台白名单。不要用“锁定最近任务”解释后台存活。
- Android 13 起发布通知需要 `POST_NOTIFICATIONS` 运行时权限；没有权限时不要启动后台通知服务，否则服务在跑但通知不可见。
- SSE 不能依赖无限读超时。helper 每 15 秒发一次心跳，客户端 120 秒没有收到任何数据就重连，并按持久化的事件游标从断点补发。
- Android 14 起 `startForeground` 传入的类型必须和 manifest 的 `foregroundServiceType` 一致：34 及以上传 `FOREGROUND_SERVICE_TYPE_SPECIAL_USE`，低版本传 0，避免使用系统不认识的类型位。
- 不引入 FCM 或厂商推送：FCM 依赖 GMS 和 Google 网络，厂商推送需要开发者账号、应用上架和各家 SDK，而且会把事件送出 tailnet；代价是后台常驻一条低优先级通知。

## Tailscale 控制台

- 控制台地址是 <https://login.tailscale.com/admin>。MagicDNS 和 HTTPS 证书都在 DNS 页面 <https://login.tailscale.com/admin/dns>。
- 开启顺序必须是先 MagicDNS，再 HTTPS Certificates 的 Enable HTTPS；只开 MagicDNS 时证书仍不可用。
- 机器 DNS 名称、在线状态和密钥过期在 <https://login.tailscale.com/admin/machines>；自定义 ACL 在 <https://login.tailscale.com/admin/acls>。
- 插件只能检测并提示，不能代替用户在控制台操作；不要尝试用 `tailscale` CLI 自动修改控制台配置。
- 控制台界面文字会随版本变化，文档和插件提示要同时给出直达 URL，不能只写菜单名。

## 常见坑

- **不要改 DSH 安装目录**。插件只通过 Cordis 扩展点和 Node 进程实现。
- **不要碰容器里的 DSH**。容器 `HOME` 不同；测试用临时 `DSH_HOME` 和 3901。
- **不要用 `tailscale serve reset`**。插件只删除自己记录的规则；测试脚本也只在目标匹配时删除。
- **状态目录按 `HOME` 隔离**。容器里的 DSH 不会读写宿主机的 `~/.dsh-mobile-remote`。
- **子模块提交后要 push 子仓库**，再在根仓库提交指针。只提交根仓库不会带上子模块内容。
- **不要提交 keystore、密码、配对密钥、token**。日志和文档中的主机名、密钥要脱敏。
- **Windows 上的 DSH 可能有两种形态**：DSH Desktop 通过 **Plugins → Add plugin** 安装插件，使用自己的 profile，不要用 `--profile web`；`dsh web` 才用 `--profile web`。插件通过 `config.tailscaleBin`、`DSH_MOBILE_TAILSCALE_BIN`、`PATH`、标准安装目录依次查找 `tailscale.exe`。
- **Windows 的 `tailscale serve` 权限因版本和安装方式而异**。在 Tailscale 1.104.7 上，普通 PowerShell 可以写入和删除 Serve 规则；不要把“必须管理员”写死。文档应让用户先按普通用户尝试，失败后再用管理员 PowerShell 或手动规则。
- **WSL + Windows Tailscale**：如果 Tailscale 只在 Windows，插件在 WSL 里看不到它，但只需要在 Windows 写一条指向 `http://127.0.0.1:39770` 的 Serve/Funnel 规则，不要为 helper 和 DSH 各写一条。先用 Windows 的 `curl.exe http://127.0.0.1:39770/__dsh_gateway/healthz` 确认能访问 WSL 网关。
- **DSH 页面的系统返回映射**：DSH Web DOM 用 `[data-sidebar-right-expand="true"]` 打开右侧边栏，`[data-sidebar-right-toggle="true"]` 收起右侧边栏，`[data-shortcut-modal="sidebar"]` 是左侧导航（打开时 `rect.left >= 0`），`[data-sidebar-toggle="true"]` 关闭左侧导航。App 的返回顺序是右栏 → 聊天、左栏 → 聊天、聊天 → `moveTaskToBack(true)` 保留 WebView；左侧栏关闭按钮在动画期间可能尚未可见，需要短暂重试。
- **DSH Desktop 运行在 Electron 下**。插件拉起网关（内置 helper）时设置 `ELECTRON_RUN_AS_NODE=1`，让 Desktop 的可执行文件以 Node 方式运行网关；普通 Node 会忽略该变量。若 Electron fuses 禁止该模式，网关会启动失败，页面和 `gateway.log` 会显示原因。
- **不要用 `session.parentSession` 判断子代理会话**。当前 DSH 的会话类型在 `session.header.origin`，`subagent` 才是子代理；侧边对话和 rewind 子会话也可能带 `parentSession`，旧版 DSH 没有 `header.origin` 时才退回检查 `parentSession`。
- **Android 构建的 JDK 下载可能很慢**。Kotlin Toolchain 默认会下载 Temurin JDK 25；网络受限时可以临时把 `androidApp/module.yaml` 的 `settings.jvm.jdk.selectionMode` 设为 `javaHome`，并 `export JAVA_HOME` 指向本机 JDK 25，验证后还原，不要把环境特定的设置提交。
- **Android SDK 许可**。工具链使用的 SDK 目录下必须有 `licenses/android-sdk-license`，否则会报“Some licenses have not been accepted”。这是本机 SDK 状态，不是仓库问题。
- **不要保留死代码**。弃用的函数和模块直接删除。
- **失败要可见**。不要用空 `catch` 悄悄吞掉网络、权限或配置错误；至少把原因交给页面或日志。
- **文档只写当前状态**。不要写修改历史、废弃方案或“以前怎样”。

## 验证矩阵

| 改动 | 至少运行 |
| --- | --- |
| 插件 Host 逻辑 | `tools/verify-plugin.sh` |
| 插件启动、路由、trusted-host | `tools/test-profile.sh` |
| App 纯逻辑 | `cd android && ./kotlin test` |
| App 编译 | `cd android && ./kotlin build` |
| release 包 | `./kotlin build -v release` + `tools/sign-android.sh` |
| 后台通知与前台服务 | `cd android && ./kotlin test && ./kotlin build`；真机确认通知栏常驻通知、电池优化入口和退到后台后的通知延迟 |

没有 Android 真机或模拟器时，WebView、相机、通知点击和国产 ROM 后台行为只能编译验证，必须在文档和回复里说明未验证。
