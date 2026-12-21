# 实现与验证状态

本文件记录当前实现范围、验证结果和未验证项。设计、安装、token 与排障说明见 [docs/README.md](docs/README.md)。

## 仓库

| 仓库 | 工作区路径 |
| --- | --- |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_web.git> | 当前目录（总仓库） |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin.git> | `plugins/dsh-mobile-remote/`（submodule） |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_app.git> | `android/`（submodule） |

## 实现范围

- 单端口网关：内置网关在回环地址提供 Basic Auth、`/dsh/vN` 路径和 `/dsh/p` helper；helper 不再占用独立端口。
- 实例路径：`v1` 分配给第一个固定实例，`v2` 依次分配并持久化；helper 固定在 `/dsh/p`。
- 网关路径共享：Tailscale Serve/Funnel 只写一条指向网关的规则；helper 内置于网关，所有实例在 `/dsh/v1`、`/dsh/v2` 下。
- Android 多入口：`MachineConfig.endpoints`、扫码自动发现其他入口、当前入口切换和失败回退。
- 网关认证：用户设置用户名和密码，插件只保存 scrypt 哈希；App 首次输入一次并加密保存。密码和清理操作只能在本机通过回环地址执行；helper 必须自己校验配对密钥，网关不再代客户端注入。
- 安全防护：密码失败锁定、指数退避、令牌桶限速、连接/并发上限、SSE/WebSocket 上限、Host 校验和临时熔断；阈值是 `settings.gateway.security` 隐藏配置，设置页只显示状态。
- 安全告警：网关把密码尝试、限流、熔断和扫描写成 `security.*` 事件；helper 通过 SSE 广播，Android App 高优先级通知，设置页显示最近 24 小时告警。
- 永久入口更换：设置页一键生成新配对密钥，旧链接和旧二维码失效；helper 关闭旧 SSE 订阅，App 需要重新扫码。
- 网关失败提示：Supervisor 读取本次启动新增的日志，按端口占用、权限、监听地址、模块加载、Node 模式和锁超时分类；设置页显示原因、实际监听地址、网关错误和最近日志。
- 环境探测：平台、WSL、容器、Tailscale 安装与登录状态、tailnet 域名。
- Serve/Funnel 对账：一条入口规则指向网关，Tailscale 端口可在设置中修改；不覆盖外部规则；不使用 `tailscale serve reset`。
- 实例登记：实例标识、心跳、token URL 重写、会话指标。
- helper：内置于网关进程，提供状态、token、事件流、永久链接 302；网关负责健康监控。
- 会话事件：完成、异常、实例上下线、网关启动、未固定实例清理。
- Settings 页面：环境、接入、实例固定、网关、自启、凭证、清理、二维码。
- trusted-host：通过 `configEditor` 自动写入 profile；支持关闭和手动降级。
- Tailscale 控制台提示：插件设置页新增配置卡片，给出控制台、DNS、Machines 和 Access controls 的直达链接，以及 MagicDNS、HTTPS 证书、DNS 名称和 ACL 的分步说明；安装文档同步补充。
- Linux systemd 用户单元自启；其他平台给出手动说明。
- Android App：加密存储、扫码配对、仪表盘、WebView 访问、设置、通知。
- WebView 兼容性：打开前检查系统 WebView 版本；页面空白时展示版本、地址和控制台错误；始终提供“在浏览器中打开”兜底。
- 打开实例前通过内置 helper 的 token 接口拉取最新 token；收到 401 自动重试；修复重定向后重复加载的竞争。
- WebView 视口修正：页面等 WebView 完成布局后再加载，避免以 0 尺寸初始化视口；随后把 `html/body/#root` 的高度写成 `window.innerHeight` 像素值，并把样式表里的 `vh`、`dvh`、`vw` 换算成由像素变量表示的表达式。这样依赖 `100dvh` 的下拉菜单和对话框不会塌缩成细边。
- WebView 弹层诊断：页面加载后用真实锚点和面板探测 CSS 锚点定位；不可用时显示 WebView 版本、User-Agent 和“在浏览器中打开”提示。
- 文档预览双指缩放：`PinchZoomWebView` 在视图层截获双指手势，阻止 WebView 把页面整体放大；`DocumentPinchZoom` 安装的页面桥接函数把两指距离变化换算成 Ctrl + 滚轮事件，派发给手指位置下的元素，交给 DSH 自带的文档缩放和底部缩放控件处理。
- 加载体验：WebView 加载层和 WebView 底色使用当前 Material 主题，跟随系统深浅色；不再固定为深色。
- App 内下载：捕获 DSH 的 `blob:`/`data:` 下载动作，按 256 KiB 分块经 JavaScript 接口交给 Android；Android 10 及以上写入 `MediaStore.Downloads`，Android 8/9 使用公共下载目录或应用外部目录。支持文件名清洗、重名编号、1 GB 上限和同时 4 个下载。
- 终端触摸滚动：只在右侧边栏的 `.xterm` 区域接管单指纵向滑动，换算成滚轮事件交给 xterm 自己的滚动容器；手指下滑看更早输出；不改变终端输入、聚焦和双指手势。
- 整屏对话框兜底：检查 `body` 下包含 `role="dialog"` 的整屏容器，宽或高接近 0 时用窗口像素尺寸固定到视口，修复设置页等点击后不可见的问题。
- 设备状态刷新：仪表盘进入页面、App 回到前台和每个自动刷新周期都会拉取机器/实例状态；刷新标记在取消或异常时也会复位。实例离线视为正常状态，不发送通知；仪表盘不再重复显示连接提示卡片。
- 系统返回键：左右侧边栏 → 聊天界面；聊天界面 → 退到后台并回到桌面，保留 WebView；DSH 页面内的弹窗先用 Escape 关闭。
- 实例页顶栏压缩为 48dp，浏览器入口改为图标；标题同时显示实例名和远程短主机名。
- 首屏体验：显式使用 WebView HTTP 缓存（DSH 资源仍按 ETag 重新校验）；加载期间显示深色加载层，并等待 DSH 启动页消失后才显示 WebView，避免露出浅色启动页。
- Windows Desktop 支持：插件支持 `tailscaleBin` 配置和 `DSH_MOBILE_TAILSCALE_BIN` 环境变量；网关启动时设置 `ELECTRON_RUN_AS_NODE=1`，适配 Electron。
- 进程级 SSE 长连接：前台界面与后台前台服务共用，同一事件按 id 去重、游标持久化、断线按游标补发。
- 后台及时通知：App 退到后台时启动 `specialUse` 前台服务，常驻一条低优先级通知，避免进程被冻结；120 秒无心跳主动重连；设置页提供忽略电池优化入口和启动失败原因。
- WorkManager 每 15 分钟轮询 `/v1/events`，作为前台服务无法运行时的兜底。
- 等待用户处理：插件从 DSH 会话事件识别 `ask_user_question`、`exit_plan_mode` 和 `approval/asked`，写入 `session.waiting`；App 按问题、计划、授权显示不同通知，可在设置里单独关闭。
- 通知深链：点击通知时等本地状态加载完成、NavHost 挂上导航图后再跳转；冷启动时不会再在导航图未就绪时调用导航而闪退。
- 实例页缓存：离开实例页时把 WebView 暂停后放入最近最少使用缓存，返回时直接复用，不再重新加载；容量可在设置页选择 0–4 个，默认 2 个。
- 插件单元测试、App JVM 单元测试、release 签名脚本。
- 版本兼容：兼容旧版 `connection.authenticatedUrl`，DSH 0.3 起改用 `webserver/entry-url` 收集带 token 的入口地址；Host 信任检查兼容旧版 `requestRejection` 和新版 `admit`；设置页路由在新版只接受 owner Peer。
- 错误提示：已固定实例没有可用访问链接时，顶部“接入状态”列出具体原因；实例卡片用“链接已就绪”“链接未生成”“链接生成失败”显示链接状态，并展示实际错误。
- 符号链接安装：网关入口判断比较真实路径，本地 `link` 安装的插件也能正常启动内置网关。

## 数据结构

- `config.json`：机器 id、配对密钥、名称、固定实例、默认实例、别名、路径。
- `instances/<id>.json`：每个 DSH 进程的心跳、端口、token URL、会话指标。
- `serve.json`：本插件拥有的 Serve 映射。
- `gateway-status.json`：网关安全状态（锁定、熔断、并发、拒绝计数；不含凭据和 IP）。
- `events.jsonl`：`session.completed`、`session.anomaly`、`session.waiting`、`instance.online|offline|removed`、`gateway.started`、`security.auth_attack|overload|rate_limited|scan|secret_rotated|password_changed`。
- helper API v1：`/healthz`、`/v1/status`、`/v1/events`、`/v1/stream`、`/v1/instances/:id/token`、`/dsh/p/<secret>/[i/:id]`。
- App 加密状态：machines、settings、cursors、instancePrefs、notifiedIds；token 不持久化。

## 验证状态

| 项 | 状态 |
| --- | --- |
| 插件 `node --test` | 本次通过（100 项） |
| 插件隔离 DSH 启动 | 本次通过（DSH 0.3.0-rc.3，临时 `DSH_HOME`，端口 3901；客户端模块出现在 boot manifest；API 200） |
| DSH 0.3 实例访问链接 | 本次通过（隔离 DSH 0.3.0-rc.3，端口 3902；通过入口事件生成 `accessUrl`，`accessError` 为空） |
| 旧版 DSH 0.2.2-rc.5 接口路径 | 本次通过（隔离 DSH 0.2.2-rc.5，端口 3903；通过旧接口生成 `accessUrl`，`accessError` 为空） |
| 从 GitHub 安装 | 本次通过（临时 profile，不带提交号，安装默认分支；bundle 出现在 `--dump-config`） |
| 真实 Tailscale 探测 | 既有记录，本次未复验（Running、tailnet 域名可读） |
| 真实 Serve 写入 | 本次未复验（当前拓扑为一条规则指向网关 39770） |
| 自动 trusted-host 写入 | 既有记录，本次未复验（可信 Host 返回 401、非法 Host 返回 403） |
| 宿主 DSH 与容器 DSH 隔离 | 既有记录，本次未复验（只读检查；容器 PID 与端口未变化） |
| App `./kotlin test` | 本次通过（51 项 JVM 单测） |
| App `./kotlin build` | 本次通过（0.2.9 / versionCode 20；仅有弃用 API 警告） |
| App release 构建与签名 | 本次通过（0.2.9 / versionCode 20；CN=DSH Mobile，包名 `com.dshmobile.app`，专用 keystore） |
| 真机 WebView 打开实例 | 既有记录（Honor Android 16 真机，WebView 158；0.1.7 页面正常渲染）；0.1.9 的加载层主题、设备刷新和 0.1.8 的弹层/双指缩放未在真机复验 |
| 弹层与视口修正 | 未在真机复验；注入脚本已在桌面 Chromium 上通过样式表改写、菜单打开和锚点探针测试 |
| 文档预览双指缩放 | 距离换算 JVM 单测通过；页面桥接脚本已在桌面 Firefox 上对真实 DSH 预览验证能修改底部缩放控件；原生双指手势代码已编译，未在真机复验 |
| App 内 blob 下载桥 | 页面侧拦截、分块和字节还原已在桌面 Chromium + 模拟 Android 接口验证；MediaStore、存储权限和真机落盘未复验 |
| 终端触摸滚动 | 注入脚本已在桌面 Chromium 上用合成触摸事件验证会派发正确方向的滚轮事件；真机 xterm 滚动手感未复验 |
| 整屏对话框兜底 | 注入脚本已在桌面 Chromium 上验证 0×0 容器会恢复为视口尺寸，正常容器不被修改；真机设置页未复验 |
| 等待用户处理通知 | 插件映射与 App 过滤通过单测；未在真实 DSH 会话中复验提问、计划审阅和授权等待 |
| 通知点击深链 | 结构性修复并通过编译；未在真机复验冷启动、后台和已打开三种点击场景 |
| 实例页后台缓存 | LRU 淘汰 4 项单测通过；WebView 复用、页面状态保持和电池影响未真机验证 |
| Tailscale 控制台提示 | 插件页面通过 JS 语法检查；未在真实 DSH 页面点击外链和复制按钮 |
| 实例页主机名标题 | 6 项 JVM 单测通过；未在真机复验顶栏显示与截断 |
| 真机相机 / 通知 / 后台行为 | 未验证（前台服务与通知链路仅通过编译和 JVM 单测） |
| 真机系统返回键 | 本次通过（左右侧边栏返回聊天，聊天界面退到后台并保留页面） |
| 真机紧凑顶栏与浏览器图标 | 本次通过（48dp 顶栏，浏览器入口为图标） |
| Windows DSH Desktop | 未验证（本机没有 Windows Desktop 运行环境） |

## 交付产物

- 插件：`plugins/dsh-mobile-remote/`（submodule；可本地 link 安装，也可从 GitHub 固定提交安装）。
- 已签名 APK：`dist/DSHMobile-0.2.9-release.apk` 和 `.sha256`；keystore 在 `android/keystore/`（别名 `dshmobile`，已被 gitignore）。
- 脚本：`tools/sign-android.sh`、`tools/verify-plugin.sh`、`tools/test-profile.sh`。
- 文档：根目录 `README.md`、`docs/`、本文件，以及插件子仓库的 `docs/DETAIL.md`。

## 未完成与限制

- 新机器仍需要一次性 `sudo tailscale set --operator=$USER`。
- 子模块内提交后需在对应子仓库 push，再在总仓库提交新的子模块指针。
- Windows/macOS 自启只提供手动说明，未实现一键命令。
- 相机权限、通知点击、国产 ROM 后台行为尚未在真机上验证；WebView 打开实例已在 Honor Android 16 真机（WebView 158）上验证。
- 0.2.1 的终端触摸滚动和整屏对话框兜底、0.2.0 的 blob 下载落盘、0.1.9 的加载层主题和设备状态刷新，以及 0.1.8 的视口单位修正、下拉菜单、工作区选择窗口尚未在真机上复验；0.2.9 的文档预览双指缩放原生手势仍需真机确认；真实 WebView 的视口单位是否被计算成 0、以及锚点探测结果需要装机确认。
- 后台及时通知依赖系统允许前台服务运行并忽略电池优化；国产 ROM 还需要用户手动允许自启动和后台运行。前台服务、通知点击和 Doze 行为尚未在真机上验证。
- 实例页缓存只在同一个 Activity 和进程内有效；旋转屏幕、系统销毁 Activity 或进程被回收后会重新加载。缓存数量越多占用内存越多，报错页面不会进入缓存。
- 等待用户处理的通知依赖 DSH 当前的会话事件名和 `approval/asked` 行为；DSH 升级后需要复核 `ask_user_question`、`exit_plan_mode`、`approval/asked` 是否仍然存在。
- App 内下载已覆盖 DSH 已有的 `blob:` 下载动作；文本预览工具栏没有新增可见下载按钮，图片/PDF/视频预览是否都有下载入口仍需真机确认。Android 8/9 的存储权限、MediaStore 落盘和大文件下载尚未真机复验。
- Windows DSH Desktop 的插件安装、`tailscaleBin` 探测和 Electron 网关启动未在真实 Desktop 环境中验证；需要按文档在 Windows 上确认。
- 永久链接依赖入口域名和配对密钥；任一变化都需要重新扫码。helper 路径固定为 `/dsh/p`，不会变化；helper 与网关同进程。
- 内置网关是唯一入口；网关进程停止时所有入口不可用（有意的 fail-closed）。
- 内置网关进程已通过单元测试和隔离 DSH 端到端检查（无凭据 401、带凭据 health 200、内置 helper 200、DSH 401 等待 token）。真实 Tailscale/Cloudflare/frp 链路和 Android WebView Basic Auth 尚未验证。
- Android 的 WebView Basic Auth 子资源认证尚未真机验证。
- 插件卸载不会自动清理 Serve 规则和网关；需要先在页面点“清理”。
