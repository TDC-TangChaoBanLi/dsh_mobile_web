# 排障

## 公网入口 401、502 或打不开

当前所有入口都先经过本机 内置网关：

```text
https://<入口>/dsh/v1/        -> DSH
https://<入口>/dsh/p/...   -> helper
```

- **401**：网关 Basic Auth 生效，输入你在插件里设置的网关密码。App 首次添加设备时输入一次，之后会自动保存。如果同时是 App 的 helper 请求，密码或配对密钥不正确也会返回 401。
- **429**：密码尝试被锁定，或请求被限速/熔断。等待 `Retry-After` 指示的秒数；如果确认是本人操作，可在服务器本机重启网关解除锁定。
- **421**：公网 Host 不在插件登记的允许列表，或请求带代理头却使用回环 Host。检查接入方式的公网地址和隧道是否改写 Host。
- **503 且设置页显示“请求熔断中”**：大量请求触发了临时熔断。等待冷却结束；如果反复触发，检查是否有异常流量，并考虑关闭公网入口。
- **无凭据也能打开**：说明 Basic Auth 漏配。插件应显示 `gateway-auth-bypass` 并禁用入口；检查 gateway.json 是否被手动改过。网关探针使用 `/__dsh_gateway/healthz`，不会和 DSH 自身的 401 混淆。
- **502/504**：内置网关在运行，但 DSH/helper 端口不对或进程未启动。检查 `gateway.json` 里的 `targets` 端口和实例实际端口。
- **连接被拒绝**：内置网关没运行。启动网关进程，或在插件里检查 `gateway.json` 路径。
- **helper 返回 `unknown path`**：请求没有经过网关。检查 Tailscale/Cloudflare/frp 的本地目标是否指向 `u_gateway_local`（默认 39770）；不要为 helper 和 DSH 各写一条规则。
- **App 子资源一直 401**：WebView 的 Basic Auth 回调没有生效。先用系统浏览器验证，再把 App 版本和页面地址发回来。


## App 打开实例后白屏，但同一链接在手机浏览器正常

这是目前最需要区分的一类问题。先确认：**浏览器和 App 的 WebView 不是同一个渲染引擎**。手机浏览器可能已经更新到较新的 Chrome，而系统 WebView 仍是旧版本，或者被厂商替换成了另一个提供方。

DSH 0.2.2 的 Web 前端产物使用了以下较新的浏览器接口：

- `Object.hasOwn`：Chrome 93 起提供；
- `Array.prototype.at`：Chrome 92 起提供；
- class static block：Chrome 94 起提供。

低于这些版本的 WebView 可能在解析或执行启动脚本时直接失败，页面只剩空白。浏览器正常、App 白屏，最常见的原因就是这里。

### 先看 App 给出的提示

当前 App 会在打开实例前检查系统 WebView 是否可用，并读取其版本。WebView 被停用或低于 94 时不再直接白屏，而是显示：

- 当前 WebView 版本；
- 最低要求的版本；
- “在浏览器中打开”按钮。

如果版本足够但仍然白屏，App 会在页面加载完成 5 秒后检查 `#root` 是否有内容，并收集控制台错误。检查到空白时，页面底部会出现诊断卡片，包含：

- 当前 WebView 版本和提供方；
- 页面地址；
- 最多 5 条控制台错误；
- “重试”“在浏览器中打开”“关闭”按钮。

“在浏览器中打开”优先使用永久入口，而不是当前带 token 的直达链接。这样即使当前 token 已经过期，浏览器也会由 helper 自动换到最新 token。

把这段诊断信息发回来，就能判断是版本、脚本错误、TLS 还是认证问题。

### 更新 WebView

在手机上打开：

```text
设置 → 应用 → 显示系统应用 → Android System WebView
```

更新到最新版本。部分手机把 WebView 实现在 Chrome 里，此时更新 Chrome。更新后完全退出 App 再重新打开。

如果手机没有 Google Play，可以：

- 在系统设置里查找“WebView 实现”或“WebView 提供方”，切换到已安装的较新实现；
- 更新厂商应用商店里的“Android System WebView”；
- 仍然无法更新时，直接用手机浏览器打开永久链接，App 只作为仪表盘和通知入口。

### 用桌面 Chrome 检查 WebView

调试版 App 已开启 WebView 调试。手机开启 USB 调试并连接电脑后，在桌面 Chrome 打开：

```text
chrome://inspect
```

可以看到当前 WebView 页面和控制台错误。正式版默认不开启调试，避免暴露页面内容。

### 其他白屏原因

- **WebView 被禁用**：系统设置里 WebView 被停用，App 无法创建页面。重新启用。
- **渲染进程崩溃**：诊断卡片会显示“WebView 渲染进程退出”。点“重试”会重新创建页面；反复崩溃时改用浏览器。
- **TLS 证书失败**：诊断卡片会显示证书错误。见下面的 TLS 一节。
- **401 或 403**：页面可能显示纯文本或认证错误，而不是完全空白。见下面的 401/403 一节。
- **页面加载很慢**：App 在页面加载完成后等 5 秒再判断空白；网络很慢时可能误报，点“关闭”即可。
- **重复加载竞争**：旧版 App 在 WebView 更新时拿 `view.url` 和目标 token URL 比较。DSH 收到 token 后会 303 到干净地址，`view.url` 随之变化，可能触发第二次加载，让 token 交换和页面加载互相打断。当前版本改为只比较“请求加载的地址”，不再因为重定向而重复加载。
- **WebView 把 100% 或视口单位解析成 0**：部分 Android 16 + WebView 158 设备上，`html, body, #root { height: 100% }` 和 `100vh`/`100dvh` 会被计算成 0，而 `window.innerHeight` 正常。页面 DOM 已经加载、可访问性树也有文字，但屏幕只剩背景色，或者菜单/对话框只剩一条细边。App 0.1.8 会等 WebView 完成布局后再加载，并把视口单位换成像素变量；旧版 App 请升级。

## App 内下拉菜单空白、只剩一条细边，或工作区选择窗口只剩遮罩

浏览器正常、只有 App 内异常时，先区分两个原因。

### 1. CSS 锚点定位不可用

DSH 0.2.2 的模型、权限、工作区等下拉菜单使用 CSS 锚点定位，需要 Chrome 125 或更高版本的 WebView。低于 125 时：

- 点击菜单后面板可能被排到可视区域之外，看起来像“没有弹出”；
- 模型选择器这类自己设置 `top/left` 的菜单可能只显示一个小框；
- 页面其它部分不受影响，所以很容易误判成 DSH 的问题。

App 0.1.8 起会在页面加载后放置一个真实的锚点和面板做探测。探测失败时页面底部出现“下拉菜单可能无法显示”诊断卡片，里面包含当前 WebView 版本和 User-Agent。处理方式：

1. 更新 Android System WebView 或 Chrome 到 125 或更高版本；
2. 完全退出 App 再打开；
3. 仍然不可用时点顶部“浏览器”打开，或把诊断卡片内容发回来。

### 2. 视口高度单位被计算成 0

部分 Android 16 + WebView 158 设备会把 `100vh`、`100dvh` 计算成 0，而 `window.innerHeight` 正常。DSH 的菜单和对话框用这些单位限制自身高度，结果是菜单只剩内边距、对话框只剩遮罩。

App 0.1.8 起：

- 等 WebView 完成布局后才开始加载页面，避免 0 尺寸初始化视口；
- 把 `html`、`body`、`#root` 的高度写成 `window.innerHeight` 像素值；
- 把样式表里的 `vh`、`dvh`、`vw` 替换成读取 `--dsh-mobile-vh` / `--dsh-mobile-vw` 的表达式，并在尺寸变化时更新变量；
- 对后加载的懒加载样式表做同样处理。

如果更新到 0.1.8 后仍然异常，请记录诊断卡片内容并说明是“菜单没有内容”还是“整个页面都缩小/留白”，两者对应的排查方向不同。

## 文档预览的双指缩放

App 0.2.1 起，右侧边栏里的图片、PDF 等文档预览可以直接双指缩放：

- 双指手势只在文档预览区域内生效；
- 缩放的是文档比例和底部缩放控件，不是整个 DSH 页面；
- 页面其它区域的双指缩放仍然关闭，避免误触把聊天界面整体放大。

双指手势由 App 的 WebView 视图层接管，不会让 WebView 自己放大页面；页面里只负责把缩放变化转换成 DSH 认识的 Ctrl + 滚轮事件派发给手指位置下的元素。

文档预览的缩放范围由 DSH 自己控制（25% 到 400%）。如果双指没有反应，先确认预览已经显示出来，并且底部能看到缩放比例控件；文本等不支持缩放的预览不会响应。

## 右侧边栏终端不能上下滑动

xterm.js 用自定义滚动容器和滚轮事件滚动历史，Android WebView 不会把单指上下滑动自动变成滚轮事件。0.2.1 起，App 只在终端区域接管单指纵向滑动，把位移换算成滚轮事件交给 xterm 自己的滚动容器：

- 单指上下滑动查看历史：手指下滑看更早的输出，手指上滑看更晚的输出；
- 点击仍然聚焦终端，双指手势仍然用于文档缩放；
- 如果终端运行的是全屏程序（alternate screen），本来就没有历史可滚，滑动可能被 xterm 转成方向键，这是正常行为；
- 横向滑动不会触发滚动。

如果仍然完全不动，先确认手势是在终端正文区域开始的，而不是在右侧栏标题、滚动条或底部控件上。

## App 内设置点击后没有可见变化

设置页是一个挂到 `body` 的整屏对话框。部分 Android WebView 会把布局视口计算成 0，点击事件其实已经触发，但对话框容器得到 0×0 的尺寸，所以屏幕上看不到变化。

0.2.1 起，App 会检查 `body` 下包含 `role="dialog"` 的整屏容器；如果宽或高接近 0，就用 `window.innerWidth` / `window.innerHeight` 的像素值把它固定到视口。正常 WebView 中容器已经铺满，不会改动。

如果更新后点击设置仍然完全没反应：

1. 确认底部“更多”菜单里的“设置”能被点到，而不是被其他浮层挡住；
2. 点顶部“浏览器”在系统浏览器里打开同一页面，确认设置正常；
3. 把 App 版本、WebView 版本和点击后的截图发回来。若遮罩出现但没有面板，属于面板布局问题；若连遮罩都没有，说明对话框没有挂载，方向不同。

## App 内点“下载”没有文件

0.2.0 起，App 会接管 DSH 的 `blob:`/`data:` 下载并保存到手机。先确认：

1. **文件保存到哪里**：Android 10 及以上在系统“下载”目录；Android 8/9 在“下载”目录，权限被拒绝时会保存到应用外部目录，并弹出实际路径。
2. **是否超过上限**：单个文件上限 1 GB，超过时会提示“文件太大”。
3. **是否同时下载太多**：最多同时进行 4 个下载。
4. **Android 8/9 存储权限**：首次启动会请求写外部存储权限。拒绝后仍能下载，但文件在应用目录，不在公共“下载”目录。
5. **页面是否真的发起下载**：文本预览右上角只有“打开方式”，没有下载按钮；下载入口在文件上下文菜单（长按文件路径或文件树里的文件行）或 DSH 自己显示的下载动作里。没有这个动作时，App 不会凭空生成文件。

如果页面提示“下载失败”，把提示和文件名发回来。大文件、特殊文件名或 MediaStore 写入失败都需要看具体错误。

浏览器里的下载行为不受影响；浏览器仍然使用自己的下载管理器。

## 系统返回键与页面缓存

App 0.1.7 起，实例页的系统返回键按 DSH 页面状态处理：

1. 右侧边栏打开时：关闭右侧边栏，回到聊天界面。
2. 左侧边栏打开时：关闭左侧边栏，回到聊天界面。
3. 聊天界面（两侧边栏都关闭）时：退到后台并回到手机桌面；App 保留当前 WebView，再次打开回到该对话。
4. 有弹窗或菜单时：先发送 Escape 关闭。
5. 侧边栏关闭动画期间：短暂等待后重试，避免误退出。

这是“退到后台”而不是“结束进程”。系统内存紧张时仍可能回收 App；再次打开会重新加载。

如果某个 DSH 页面版本调整了侧边栏结构，返回键可能退化为直接退出 App；届时把 DSH 版本和页面状态告诉开发者。

WebView 的缓存：

- 系统 WebView 的 HTTP 缓存默认开启；App 在 0.1.4 中显式使用 `LOAD_DEFAULT`。
- DSH 的 HTML 和静态资源响应带 `cache-control: no-cache` 和 ETag，所以每次打开会重新校验，未变化时使用 304，不会完整重下。
- 登录 cookie 默认保留 30 天；DOM 存储和 localStorage 保持开启。
- 首次打开仍需执行 DSH 的前端脚本，这是主要耗时；加载期间 App 显示深色加载层，减少黑屏闪烁。

## 安装插件时报 spawn pnpm ENOENT

DSH 的插件管理器会从**它自己的进程环境**调用 `pnpm`。以下情况会找不到：

- 只在一个终端里临时 `export PATH` 指向 `.tools/node_modules/.bin`；
- 通过 `npm install --prefix .tools pnpm@10` 装了本地 pnpm，但从桌面图标或另一个终端启动 DSH；
- pnpm 不在 DSH 进程的 `PATH` 中。

DSH Desktop 和 `dsh web` 都可能有这个问题，因为插件管理是由 DSH 进程调用的，不是由你的当前终端调用。

处理：

1. 安装全局 pnpm：

```bash
npm install -g pnpm@10
```

2. 在启动 DSH 的同一个环境里确认：

```bash
pnpm --version
```

3. 完全退出 DSH（Desktop 连托盘一起退出），再重新启动，重新安装插件。

Windows 上如果 `npm install -g pnpm@10` 之后仍然找不到，检查 `%APPDATA%\npm` 是否在 PATH 中。也可以在 profile 的 `plugin-manager` 行配置 `pnpmCommand` 为 `pnpm.cmd` 的绝对路径：

```yaml
- id: plugin-manager
  name: "@deepseek-ai/dsh-plugin-manager"
  config:
    pnpmCommand: 'C:\path\to\pnpm.cmd'
```

只把 pnpm 放在当前终端 PATH 里，对已经在运行的 DSH 或从图形界面启动的 DSH Desktop 不生效。

## 内置网关启动失败

设置页的“接入状态”会显示具体原因，下方“内置网关”卡片会显示网关错误和最近日志。常见原因：

| 原因代码 | 含义 | 处理 |
| --- | --- | --- |
| `gateway-port-in-use` | 监听端口已被占用，或被系统保留 | 换一个空闲端口，或结束占用端口的进程；改端口后同步 Tailscale/Cloudflare/frp 的本地目标 |
| `gateway-port-permission` | 没有权限监听该端口 | 换端口；Windows 上检查系统保留的端口段 |
| `gateway-listen-failed` | 监听地址在本机不可用 | 只填回环地址，例如 `127.0.0.1:41000` |
| `gateway-process-exited` | 网关进程启动后立即退出 | 看 `gateway.log`；日志为空时优先怀疑 Electron 的 `ELECTRON_RUN_AS_NODE` 或执行策略 |
| `gateway-not-listening` | 进程没有在 8 秒内监听端口 | 看 `gateway.log`，确认端口和启动参数 |
| `gateway-lock-timeout` | 等待其它 DSH 实例完成网关启动超时 | 稍后重试；检查状态目录下的 `locks/gateway.lock` |
| `gateway-module-failed` | 网关程序加载失败 | 重新安装插件；确认 Node/Electron 版本兼容 |
| `gateway-run-as-node-failed` | DSH Desktop 没有以 Node 模式运行网关 | 改用 `dsh web`，或检查 Electron 的 RunAsNode 设置 |
| `access-link-error` | 实例没有生成带登录令牌的访问链接 | 查看实例卡片里的具体原因；升级 DSH 后确认默认的 Token 登录组件已启用，必要时更新插件 |

排查时可以执行：

```bash
# Linux/WSL
ss -ltnp | grep -E '39770|39771'
curl -i http://127.0.0.1:<实际端口>/__dsh_gateway/healthz

# Windows PowerShell
Get-NetTCPConnection -LocalPort <实际端口> -State Listen
curl.exe -i http://127.0.0.1:<实际端口>/__dsh_gateway/healthz
```

Windows 启用 WSL 镜像网络时，WSL 的临时端口段会被 Windows 当作保留区间；如果默认 `39770` 落在其中，Windows 进程绑定会得到 `EADDRINUSE`，但 `netstat` 看不到监听者。此时换一个区间外的端口（例如 `127.0.0.1:41000`）即可。

插件启动时会结束版本号不同的旧网关并启动新版本；如果端口和日志都正常，但行为仍像旧版本，先检查 `gateway.pid` 里的 `version`，必要时结束网关进程或改一次监听端口再改回来。

## DSH Desktop 自动更新失败或重启后仍是旧版本

现象：桌面端已经下载更新包，但自动更新后没有正常重启；手动打开后版本仍是旧的；禁用或卸载本插件后更新恢复正常。

原因是旧版本插件在 DSH Desktop 下把网关作为脱离 DSH 的独立进程运行，网关同样使用桌面程序的可执行文件。DSH 退出后该进程仍在运行，桌面更新程序无法替换程序文件，所以更新没有安装成功。

0.5.3 及以后版本会在桌面端把网关绑定到当前 DSH 进程，并在 DSH 退出、自动更新或父进程消失时结束网关。如果当前安装的仍是旧版本，先禁用插件完成一次桌面更新，或更新到包含该修复的插件版本并重启 DSH Desktop，再重新启用插件。

## 401：认证失败

含义：Host 已经通过信任检查，但请求没有有效 token 或 cookie。

常见原因：

- 使用的是 DSH 重启前的直达链接，token 已失效；
- DSH 刚重启，插件心跳还没把新 token 写入实例记录，永久链接短暂跳到旧 token；
- 浏览器 cookie 过期或被清除；
- App 保存的配对密钥已经轮换，helper 拒绝请求；
- 访问的实例端口不对，cookie 的 `host:port` 对不上。

处理：

1. 用永久入口重新打开；等 10 秒左右再试一次，让心跳刷新。
2. App 在 401 时会自动重新取 token，最多两次；仍然失败时点“重试”或重新配对。
3. 在插件页面确认实例在线，并且 `accessUrl` 不是旧的。
4. 如果刚轮换过配对密钥，App 必须重新扫码。

## 403：Host 不被信任

含义：请求的 `Host` 不在 DSH 的信任范围，还没有进入浏览器认证。

处理：

1. 打开 **Settings → DSH 移动端**，看接入卡片是否提示 `trusted-host-missing`。
2. 点“自动写入 trusted-host”重试。
3. 确认 profile 中有不带端口的 tailnet 域名：

```yaml
- id: connection
  name: "@deepseek-ai/dsh-client-connection"
  inject: [webStartup]
  config:
    trustedHosts:
      - <tailnet-host>
```

4. 临时启动时可以加：

```bash
dsh --profile web --trusted-host <tailnet-host>
```

5. 确认访问的域名和写入的域名完全一致，包括大小写和 `.ts.net` 后缀。

## TLS 证书失败

含义：手机不信任 Tailscale 为 `<tailnet-host>` 提供的证书。

处理：

1. 打开 Tailscale 控制台的 DNS 页面 <https://login.tailscale.com/admin/dns>：
   - 确认 **MagicDNS** 已开启；
   - 在 **HTTPS Certificates** 区域点 **Enable HTTPS** 并确认；
   - 如果按钮不可用，先完成 MagicDNS，等几秒再刷新。
2. 打开 <https://login.tailscale.com/admin/machines>，确认运行 DSH 的机器在线，并记下它的 **DNS name**；证书必须用这个名称签发。
3. 在宿主机执行：

```bash
tailscale cert <tailnet-host>
tailscale serve status
```

4. 用手机浏览器打开 `https://<tailnet-host>`，确认浏览器也不报证书错误。
5. 检查手机系统时间是否正确。
6. 某些厂商 WebView 不读取用户安装的 CA；Tailscale 使用公开可信证书，通常不需要手动安装 CA。
7. 浏览器能打开但 WebView 不能时，优先更新 WebView，或直接用浏览器。

## 电脑打不开 tailnet 地址

现象：在运行 DSH 的电脑上，浏览器打不开 `https://<tailnet-host>:<端口>` 或永久入口，但 `tailscale status` 显示 `Running` 或 `Connected`，手机有时反而能打开。

常见原因是电脑上的 VPN 或代理接管了 HTTPS 请求，把 `.ts.net` 域名发给了代理服务器；代理通常无法解析 MagicDNS，也访问不到 tailnet。

处理：

1. 临时退出或关闭系统 VPN/代理，再刷新浏览器。Windows 在 **设置 → 网络和 Internet → 代理**，macOS 在 **系统设置 → 网络 → 代理**；能打开就说明是代理分流问题。
2. 必须保留代理时，在代理软件的分流规则中把 `*.ts.net`（或具体的 `<tailnet-host>`）设为直连（DIRECT）。
3. 如果代理支持按 IP 分流，同时把 `100.64.0.0/10` 设为直连；这是 Tailscale 节点地址所在的网段。
4. 浏览器有独立代理设置时（例如 Firefox），在“不使用代理”列表中加入 `<tailnet-host>` 或 `.ts.net`。Chrome、Edge 一般跟随系统代理。
5. 代理如果启用了远程 DNS，确保 `.ts.net` 不走远程 DNS，否则本地解析不到 MagicDNS 名称。
6. 改完后重启浏览器。Windows 可以执行 `ipconfig /flushdns`，Linux 可以重启浏览器或清理 DNS 缓存。
7. 仍然打不开时，检查域名解析和证书：

```bash
# Windows
nslookup <tailnet-host>

# Linux
getent hosts <tailnet-host>

tailscale status
tailscale cert <tailnet-host>
```

应该能解析到 `100.x.x.x` 的 Tailscale 地址，并且 `tailscale cert` 能成功。解析不到或证书失败时，按上一节和 Tailscale 控制台检查。

## helper 不可达

现象：仪表盘显示机器不可达，或者永久链接返回 503 / 连接失败。

检查：

```bash
# helper 是否在跑
curl -s http://127.0.0.1:<helper-http-port>/healthz

# 不带 Bearer 时应当是 401
curl -i https://<tailnet-host>/v1/status

# 带 Bearer 时应当返回状态
curl -H "Authorization: Bearer <secret>" https://<tailnet-host>/v1/status
```

常见原因：

- helper 没有启动：在插件页面点“重启 helper”。
- 网关端口被占用：插件会按 `gateway-errors.js` 的分类提示换端口；helper 已内置于网关，不再有独立端口。手动 Serve 规则应始终指向 `u_gateway_local`。
- DSH 以 systemd 服务运行且 `KillMode=control-group`：插件拉起的 helper 会随服务停止。启用 helper 自启单元，或把服务改为 `KillMode=process`。
- 网关崩溃：看状态目录下的 `gateway.log`；网关同时承载 helper，重启网关即可恢复 helper。
- 防火墙或 Tailscale ACL 阻止了访问。

## Serve 规则问题

检查：

```bash
tailscale serve status
```

常见原因：

- Linux：没有执行 `sudo tailscale set --operator=$USER`，插件无法写规则。
- Windows：`tailscale serve` 写权限不足。先在普通 PowerShell 里测试；如果出现 `access denied`，用管理员 PowerShell 执行同样的 Serve 命令，或让 DSH 以管理员权限运行。DSH Desktop 不需要默认以管理员运行，先让插件尝试。
- Windows Desktop：页面显示 `tailscale-missing`，通常是 `tailscale.exe` 不在 PATH 和标准目录。设置 `tailscaleBin` 或用户环境变量 `DSH_MOBILE_TAILSCALE_BIN`，然后完全退出并重新启动 Desktop。
- Windows Desktop：helper 启动失败。插件已用 `ELECTRON_RUN_AS_NODE=1` 让 Electron 以 Node 方式运行 helper；如果 Electron 的 fuses 禁止该模式，需要用 Node 手动启动 helper，或改用 `dsh web`。
- WSL：插件在 WSL 内找不到 `tailscale`，或者 Tailscale 只安装在 Windows。优先在 WSL 内安装 Linux 版 Tailscale；只用 Windows Tailscale 时，在 Windows 上写一条指向 `http://127.0.0.1:39770` 的 Serve/Funnel 规则，不要为实例和 helper 各写一条。
- 目标端口被别的 Serve 规则占用；插件会报告 `serve-port-in-use`，不会覆盖别人的规则。请在“接入方式”里换一个端口，或先停用冲突的接入方式。
- DSH 的 `3080` 被占用：DSH 不会自动换端口，启动会失败。用 `--port 0` 让系统分配空闲端口，或显式指定一个空闲端口；插件会读取实际端口并更新 Serve 目标。
- 端口被 Tailscale 拒绝；插件会报告具体错误，不会自动换端口。先确认控制台 DNS 页面已启用 MagicDNS 和 HTTPS 证书（<https://login.tailscale.com/admin/dns>），Funnel 还要确认端口是 443、8443 或 10000。
- 手动执行过 `tailscale serve reset`，把插件规则清掉了；在插件页面点“刷新”或重启 DSH 重新对账。

不要用 `tailscale serve reset` 清理本项目；插件页面提供“清理”操作，只删除自己拥有的规则。

## App 在后台收不到通知

先区分“晚到”和“没到”：

1. 打开 App 设置页，看“后台通知”卡片有没有红色错误提示。
2. 正常情况下，App 退到后台后通知栏会出现一条低优先级的“后台通知监听中”。没有这条通知，说明前台服务没有启动。
3. 点“允许后台运行”，在系统对话框中允许忽略电池优化。国产系统（MagicOS、MIUI、ColorOS 等）还要在系统设置里允许自启动和后台运行，并把省电策略改为“无限制”。
4. 锁定最近任务只能防止手动清理，不能阻止系统冻结进程，也不能让 WorkManager 突破 15 分钟的最小轮询周期，不能代替上面的设置。
5. 确认手机 Tailscale 处于连接状态，并且 DSH Mobile 在 Tailscale 的按应用代理允许列表中。
6. 极长时间息屏会进入 Doze，系统可能暂停网络；恢复后 App 会从事件游标继续补发，不会丢事件。
7. 如果设置页显示“系统不允许在后台启动通知服务”，先回到 App 前台再退到后台重试；仍然失败时检查系统的后台启动限制。

会话等待你处理时也会提醒，包括三种情况：

- 模型调用 `ask_user_question` 提问；
- 计划模式下调用 `exit_plan_mode` 提交计划审阅；
- 会话的 approval policy 为 `ask`，工具正在等待授权。

如果这些提醒没有出现，先确认设置页的“等待你处理时提醒”开关已打开。授权等待还取决于会话的 approval policy：`never` 时 DSH 会直接拒绝请求，不会产生等待，也不会有通知。计划模式下只是输出计划文本、没有调用 `exit_plan_mode` 时，同样不会产生等待事件。

WorkManager 只是兜底：它的周期任务最小间隔是 15 分钟，而且会被系统继续延迟。如果大约每十几分钟才收到一次通知，说明兜底在工作，实时链路没有生效。

## 从实例返回后再进入仍重新加载

0.2.5 起，离开实例页时 App 会把 WebView 暂停后保留在后台，再次进入直接恢复，不再重新加载。如果仍然重新加载，依次检查：

1. 打开 App 的 **设置 → 访问 → 保留后台页面**，确认不是“0 个页面”。
2. 旋转屏幕、系统重建 Activity 或 App 进程被回收后，缓存会清空，这是正常的；返回实例会重新加载。
3. 手机内存紧张时系统可能回收后台页面；可以适当减少保留数量。
4. 上次页面本身报错（HTTP 403/5xx、TLS 证书失败、空白或渲染进程退出）时不会缓存，修好错误后再进入即可。
5. 清除全部数据或移除机器会销毁对应缓存。
6. DSH 或宿主机重启后，缓存页面里的连接可能已经失效；点实例页顶栏的刷新按钮重新取 token 即可，其他后台页面不受影响。

## 点击通知后 App 不打开或闪退

0.2.4 修复了冷启动时的深链导航问题：App 从通知启动时还在读取本地加密状态，导航图尚未挂载，旧版本会提前跳转并抛异常，表现为点击通知后 App 直接退出。

如果升级到 0.2.4 后仍然出现：

1. 确认系统通知权限和电池优化设置正常，先手动打开 App 一次，再退到后台点通知测试。
2. 用数据线连接手机，执行 `adb logcat -c`，再点一次通知，然后执行 `adb logcat | grep -E "AndroidRuntime|FATAL EXCEPTION"` 抓取崩溃堆栈。
3. 如果日志里出现导航相关异常，记录 App 版本、手机型号和日志后再反馈。

## App 连不上机器

- 打开 <https://login.tailscale.com/admin/dns>，确认 MagicDNS 和 HTTPS Certificates 都已开启。
- 打开 <https://login.tailscale.com/admin/machines>，确认运行 DSH 的机器在线且密钥没有过期。
- 如果自定义过访问控制，在 <https://login.tailscale.com/admin/acls> 确认手机可以访问这台机器和实际使用的 Serve 端口；默认 allow all 不需要修改。
- 手机 Tailscale 是否已连接，且登录同一账号。
- 是否把 DSH Mobile 排除在 Tailscale 的按应用代理之外。Android 的 Tailscale 可以按应用分流，App 必须在允许列表内。
- 手机是否能打开 `https://<tailnet-host>`；打不开时先解决网络，不要先改 App。
- 机器名是否变化；变化后旧永久链接会失效，需要重新扫码。
- 是否在容器或 WSL 里运行 DSH：默认不会跨环境操作宿主机 Tailscale。容器需要按 [安装与配置：Linux 容器](install.md#一电脑安装-tailscale) 挂载宿主机的 Tailscale socket 和 CLI；WSL 优先在 WSL 内安装 Tailscale，或使用手动配置。

## 多实例问题

- 每个 DSH 实例都需要安装并加载本插件，才能生成 token 链接。
- 未安装插件的实例可以被发现，但只显示为“未安装插件”，不能打开。
- 实例端口相互独立；端口变化后旧直达链接失效，但永久链接不受实例端口影响。
- 如果两个实例的 profile 和工作目录都相同，实例标识会相同；请用不同 profile 或不同工作目录启动。

## 日志与诊断位置

| 内容 | 位置 |
| --- | --- |
| 插件状态 | `~/.dsh-mobile-remote/`（或 `DSH_MOBILE_STATE_DIR`） |
| 网关日志（含 helper） | 状态目录下的 `gateway.log` |
| 网关日志 | 状态目录下的 `gateway.log` |
| 实例 token 记录 | 状态目录下的 `instances/<id>.json` |
| 事件 | 状态目录下的 `events.jsonl` |
| DSH 配置层 | `dsh --profile web --dump-config` |
| App 本地状态 | Android Keystore 加密文件，位于 App 的 `noBackupFilesDir` |

提交问题时，请先删除或替换日志中的 `<secret>`、`token`、主机名等敏感信息。

## 清除与重新配对

App 设置里有“清除数据”。清除后：

- 删除 App 本地机器配置和加密状态；
- 删除 WebView cookie 和本地存储；
- 取消通知轮询并停止后台通知服务。

服务端要同时轮换配对密钥时，在插件页面点“轮换密钥”。轮换后旧永久链接和旧二维码立即失效，需要用新二维码重新配对。

## 仍然无法解决

按以下顺序收集信息：

1. 插件页面的环境、接入、helper 卡片状态；
2. `tailscale status` 和 `tailscale serve status`；
3. `curl -i https://<tailnet-host>/healthz`；
4. App 白屏诊断卡片中的 WebView 版本和控制台错误；
5. `gateway.log` 的最后几十行（先脱敏）。

有了这些信息，才能区分是网络、证书、Host 信任、token、helper 还是 WebView 引擎问题。


## 安全告警与临时锁定

设置页顶部会显示最近 24 小时的安全告警；App 在后台通知服务运行时会收到系统通知。告警类型见 [公网暴露安全说明](public-exposure-security.md#主动安全告警)。

- 密码被连续尝试：入口会临时锁定，期间错误密码返回 429；等锁定结束，或在服务器本机重启网关立即清除。
- 请求量异常：入口会限速或熔断，返回 429/503；冷却结束后自动恢复。
- 大量无关请求：通常是扫描器；如果不需要公网访问，建议关闭 Funnel/Cloudflare/frp，只保留 Tailscale Serve。
- 永久入口可能泄露：在设置页点“立即更换永久入口”；旧链接和旧二维码立即失效。若怀疑密码也泄露，还要在服务器本机更换网关密码。

安全阈值是隐藏配置，不在设置页显示。需要调整时按 [公网暴露安全说明](public-exposure-security.md#隐藏安全配置) 修改 `~/.dsh-mobile-remote/config.json` 的 `settings.gateway.security`，然后重启 DSH。
