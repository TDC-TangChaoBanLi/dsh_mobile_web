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
# 插件单元测试（36 项）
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
- DSH 0.2.2 只接受回环、监听地址或 `connection.trustedHosts` 中的 authority。
- 不带端口的 entry 匹配任意端口。
- 插件通过 `configEditor` 写 profile 的 `connection` 行；写入后重启 DSH 不需要再加 `--trusted-host`。
- 403 是 Host 被拒绝；401 是 Host 已通过但未认证。排障时先区分这两个状态。

### token

- 每个 DSH 进程启动时生成新的 launch token，32 字节随机值，Base64URL 编码。
- `ctx.connection.authenticatedUrl(baseUrl)` 把 token 作为 `?token=` 加到地址上。
- token 不绑定 authority；DSH 在 `GET /?token=...` 时检查 Host 和 token，然后为 `host:port` 签发带签名的 `HttpOnly` cookie，并 303 到 `./`。
- cookie 默认 30 天，由 `connection.cookieMaxAgeDays` 控制。
- 因此插件可以把回环 token URL 改写成 tailnet 地址，不需要重启 DSH。
- 插件不固定 token；固定的是机器配对密钥 `secret`。永久链接由 helper 在请求时读取当前 `accessUrl` 再 302。
- helper 已有 `/v1/instances/:id/token` 返回当前 token URL；App 在打开实例前调用它，不要新增推送 token 的机制。

### 插件 API

- `ctx.webServer.register({ kind: 'exact', path, handler })` 注册插件路由。
- `ctx.connection.requestRejection(req)` 复用 DSH 的 Host/Origin 和 cookie 准入。
- `ctx.webServer.port` 是 DSH 实际监听端口。
- `ctx.get('configEditor')` 用于持久化配置；没有时要在页面提供手动降级。
- 插件页面用 `fetch('/dsh-mobile/api/state')` 和 `/dsh-mobile/api/action`，依赖 DSH 的 cookie 认证。

## Android 事实

- App 是 Kotlin Toolchain + Jetpack Compose 单模块应用，包名 `com.dshmobile.app`。
- 版本唯一来源是 `android/androidApp/module.yaml` 的 `versionName` / `versionCode`。
- WebView 访问实例，先向 helper 取 token URL。
- DSH 0.2.2 前端产物使用 `Object.hasOwn`（Chrome 93）、`Array.prototype.at`（Chrome 92）和 class static block（Chrome 94）；WebView 低于 94 会白屏。
- App 用 `WebView.getCurrentWebViewPackage()` 读取 WebView 版本；版本未知时不阻止加载，交给诊断。
- `WebViewClient.onPageFinished` 后等待 5 秒，用 JS 检查 `#root` 是否为空，并把控制台错误一起展示。
- `AndroidView` 的 `update` 不能拿 `view.url` 和目标 URL 比较。DSH 收到 token 后会 303 到干净地址，`view.url` 会变化，比较会导致重复加载。应只比较“请求加载的地址”。
- 部分 Android 16 + WebView 158 设备上，`html, body, #root { height: 100% }` 和 `100vh` 会被计算成 0，而 `window.innerHeight` 仍是 729 左右。此时 DOM 已加载、可访问性树有文字，但屏幕只剩背景色。`WebViewViewportFix` 会在 `onPageCommitVisible` / `onPageFinished` 注入 `window.innerHeight` 像素高度，并监听 `resize`、`orientationchange` 和 `visualViewport.resize`。
- 调试 WebView 时，可以临时在 release 构建中强制调用 `WebView.setWebContentsDebuggingEnabled(true)`，安装后执行 `adb forward tcp:9222 localabstract:webview_devtools_remote_<pid>`，用 `curl http://127.0.0.1:9222/json` 拿页面 URL，用 CDP 的 `Runtime.evaluate` 和 `Page.captureScreenshot` 检查 DOM、CSS 和渲染结果。诊断完要恢复为仅调试版开启。
- 401 时重新取 token 并重载，最多两次；403 提示 trusted-host；TLS 错误提示证书。
- App 始终提供“在浏览器中打开”兜底；桌面浏览器和 WebView 版本可能不同。
- 调试版 App 开启 `WebView.setWebContentsDebuggingEnabled(true)`，可用 `chrome://inspect` 查看控制台。
- 机器密钥保存在 Android Keystore AES-GCM 加密的 `noBackupFilesDir`；不要持久化 token。

## 常见坑

- **不要改 DSH 安装目录**。插件只通过 Cordis 扩展点和 Node 进程实现。
- **不要碰容器里的 DSH**。容器 `HOME` 不同；测试用临时 `DSH_HOME` 和 3901。
- **不要用 `tailscale serve reset`**。插件只删除自己记录的规则；测试脚本也只在目标匹配时删除。
- **状态目录按 `HOME` 隔离**。容器里的 DSH 不会读写宿主机的 `~/.dsh-mobile-remote`。
- **子模块提交后要 push 子仓库**，再在根仓库提交指针。只提交根仓库不会带上子模块内容。
- **不要提交 keystore、密码、配对密钥、token**。日志和文档中的主机名、密钥要脱敏。
- **Windows 上的 DSH 可能有两种形态**：DSH Desktop 通过 **Plugins → Add plugin** 安装插件，使用自己的 profile，不要用 `--profile web`；`dsh web` 才用 `--profile web`。插件通过 `config.tailscaleBin`、`DSH_MOBILE_TAILSCALE_BIN`、`PATH`、标准安装目录依次查找 `tailscale.exe`。
- **Windows 的 `tailscale serve` 权限因版本和安装方式而异**。在 Tailscale 1.104.7 上，普通 PowerShell 可以写入和删除 Serve 规则；不要把“必须管理员”写死。文档应让用户先按普通用户尝试，失败后再用管理员 PowerShell 或手动规则。
- **DSH 页面的系统返回映射**：DSH Web DOM 用 `[data-sidebar-right-expand="true"]` 打开右侧边栏，`[data-sidebar-right-toggle="true"]` 收起右侧边栏，`[data-shortcut-modal="sidebar"]` 是左侧导航（打开时 `rect.left >= 0`），`[data-sidebar-toggle="true"]` 关闭左侧导航。App 的返回顺序是右栏 → 聊天、左栏 → 聊天、聊天 → `moveTaskToBack(true)` 保留 WebView；左侧栏关闭按钮在动画期间可能尚未可见，需要短暂重试。
- **DSH Desktop 运行在 Electron 下**。插件拉起 helper 时设置 `ELECTRON_RUN_AS_NODE=1`，让 Desktop 的可执行文件以 Node 方式运行 helper；普通 Node 会忽略该变量。若 Electron fuses 禁止该模式，helper 会启动失败，页面和 `helper.log` 会显示原因。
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

没有 Android 真机或模拟器时，WebView、相机、通知点击和国产 ROM 后台行为只能编译验证，必须在文档和回复里说明未验证。
