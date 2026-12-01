# 排障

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
- **WebView 把 100% 解析成 0**：部分 Android 16 + WebView 158 设备上，`html, body, #root { height: 100% }` 被计算成 0，而 `window.innerHeight` 正常。页面 DOM 已经加载、可访问性树也有文字，但屏幕只剩背景色。App 0.1.3 会在页面加载后把这三个元素的高度写成 `window.innerHeight` 对应的像素值，并监听窗口尺寸变化；旧版 App 请升级。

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

1. 在 Tailscale 管理后台确认已启用 HTTPS 证书。
2. 在宿主机执行：

```bash
tailscale cert <tailnet-host>
tailscale serve status
```

3. 用手机浏览器打开 `https://<tailnet-host>`，确认浏览器也不报证书错误。
4. 检查手机系统时间是否正确。
5. 某些厂商 WebView 不读取用户安装的 CA；Tailscale 使用公开可信证书，通常不需要手动安装 CA。
6. 浏览器能打开但 WebView 不能时，优先更新 WebView，或直接用浏览器。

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
- helper 端口被占用：插件会从 `39765` 向后找空闲端口；看页面显示的端口。
- DSH 以 systemd 服务运行且 `KillMode=control-group`：插件拉起的 helper 会随服务停止。启用 helper 自启单元，或把服务改为 `KillMode=process`。
- helper 崩溃：看状态目录下的 `helper.log`。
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
- WSL：插件在 WSL 内找不到 `tailscale`，或者 Tailscale 只安装在 Windows。请在 WSL 内安装 Linux 版 Tailscale，或把 DSH 放到 Windows 上运行。
- 目标端口被别的 Serve 规则占用；插件会自动换端口，不会覆盖别人的规则。
- DSH 的 `3080` 被占用：DSH 不会自动换端口，启动会失败。用 `--port 0` 让系统分配空闲端口，或显式指定一个空闲端口；插件会读取实际端口并更新 Serve 目标。
- 端口被 Tailscale 拒绝；插件会尝试下一个候选端口，超过次数后报告失败。
- 手动执行过 `tailscale serve reset`，把插件规则清掉了；在插件页面点“刷新”或重启 DSH 重新对账。

不要用 `tailscale serve reset` 清理本项目；插件页面提供“清理”操作，只删除自己拥有的规则。

## App 连不上机器

- 手机 Tailscale 是否已连接，且登录同一账号。
- 是否把 DSH Mobile 排除在 Tailscale 的按应用代理之外。Android 的 Tailscale 可以按应用分流，App 必须在允许列表内。
- 手机是否能打开 `https://<tailnet-host>`；打不开时先解决网络，不要先改 App。
- 机器名是否变化；变化后旧永久链接会失效，需要重新扫码。
- 是否在容器或 WSL 里运行 DSH：容器内的 `HOME` 与宿主机不同，插件按 `HOME` 隔离状态，不会操作宿主机的 Tailscale。

## 多实例问题

- 每个 DSH 实例都需要安装并加载本插件，才能生成 token 链接。
- 未安装插件的实例可以被发现，但只显示为“未安装插件”，不能打开。
- 实例端口相互独立；端口变化后旧直达链接失效，但永久链接不受实例端口影响。
- 如果两个实例的 profile 和工作目录都相同，实例标识会相同；请用不同 profile 或不同工作目录启动。

## 日志与诊断位置

| 内容 | 位置 |
| --- | --- |
| 插件状态 | `~/.dsh-mobile-remote/`（或 `DSH_MOBILE_STATE_DIR`） |
| helper 日志 | 状态目录下的 `helper.log` |
| 实例 token 记录 | 状态目录下的 `instances/<id>.json` |
| 事件 | 状态目录下的 `events.jsonl` |
| DSH 配置层 | `dsh --profile web --dump-config` |
| App 本地状态 | Android Keystore 加密文件，位于 App 的 `noBackupFilesDir` |

提交问题时，请先删除或替换日志中的 `<secret>`、`token`、主机名等敏感信息。

## 清除与重新配对

App 设置里有“清除数据”。清除后：

- 删除 App 本地机器配置和加密状态；
- 删除 WebView cookie 和本地存储；
- 取消通知轮询。

服务端要同时轮换配对密钥时，在插件页面点“轮换密钥”。轮换后旧永久链接和旧二维码立即失效，需要用新二维码重新配对。

## 仍然无法解决

按以下顺序收集信息：

1. 插件页面的环境、接入、helper 卡片状态；
2. `tailscale status` 和 `tailscale serve status`；
3. `curl -i https://<tailnet-host>/healthz`；
4. App 白屏诊断卡片中的 WebView 版本和控制台错误；
5. `helper.log` 的最后几十行（先脱敏）。

有了这些信息，才能区分是网络、证书、Host 信任、token、helper 还是 WebView 引擎问题。
