# DSH Mobile

把本机 DSH 发布到 Tailscale 私有网络，让同一 tailnet 内的手机浏览器或 Android App 访问。插件负责 Tailscale Serve、访问链接和 helper；手机端只负责打开页面和显示状态。

## 前置条件

电脑：

- 已安装 DSH，版本在 `>=0.2.2-rc.5 <0.3.0` 范围内。
- 已安装 Node.js 22 或更高版本。
- 已安装 Tailscale，并登录你的 tailnet。
- 已启用 MagicDNS 和 HTTPS 证书。
- 已安装 pnpm 10 或更高版本；没有 pnpm 时见下面的安装方法。

手机：

- 已安装 Tailscale，并登录同一个 tailnet。
- Android 8.0（API 26）或更高版本。
- 系统 WebView 为 Chrome 94 或更高版本。低于该版本时 DSH 页面可能白屏，App 会提示改用手机浏览器。
- DSH 0.2.2 的模型、权限、工作区等下拉菜单使用 CSS 锚点定位，需要 Chrome 125 或更高版本。低于 125 时页面仍可打开，但下拉菜单不可用；App 会显示诊断提示，此时请更新 WebView 或改用手机浏览器。

## 安装插件

插件安装由 DSH 的插件管理器调用 pnpm 完成，所以需要 pnpm 10 或更高版本。

先确认：

```bash
pnpm --version
```

没有 pnpm 时，任选一种安装方式：

```bash
npm install -g pnpm@10
```

```bash
corepack enable
corepack prepare pnpm@10 --activate
```

### 方式一：从 GitHub 安装（不需要克隆本仓库）

在 Linux / macOS / WSL 终端或 Windows PowerShell 中执行：

```bash
dsh plugin --profile web add \
  "github:TDC-TangChaoBanLi/dsh_mobile_plugin"
```

DSH Desktop 则在 **Plugins → Add plugin** 中粘贴同一个地址：

```text
github:TDC-TangChaoBanLi/dsh_mobile_plugin
```

### 方式二：从本地源码安装（需要克隆）

```bash
git clone --recurse-submodules https://github.com/TDC-TangChaoBanLi/dsh_mobile_web.git
cd dsh_mobile_web

# 只有没有全局 pnpm 时才需要；它会在仓库内准备一个本地副本
npm install --prefix .tools pnpm@10
```

Linux / macOS / WSL 终端：

```bash
export PATH="$PWD/.tools/node_modules/.bin:$PATH"
dsh plugin --profile web add "$PWD/plugins/dsh-mobile-remote"
```

Windows PowerShell：

```powershell
$env:PATH = "$PWD\.tools\node_modules\.bin;$env:PATH"
dsh plugin --profile web add "$PWD/plugins/dsh-mobile-remote"
```

本地源码安装是链接方式，之后在子模块里 `git pull` 并重启 DSH 即可；GitHub 安装是复制方式，更新时需要重新执行安装命令。

必须使用插件仓库 `dsh_mobile_plugin` 的地址；总仓库根目录不是插件包。

安装后重启 DSH。

## 配置 Tailscale

Tailscale Serve 用来把本机端口安全地发布到 tailnet。不同系统的一次性准备不同：

### Linux

在 **Linux 终端**执行一次：

```bash
sudo tailscale set --operator=$USER
```

之后当前用户可以直接运行 `tailscale serve`。

### Windows

Windows 直接使用 `tailscale serve`；`--operator` 是 Linux 的配置。

**DSH Desktop**：从开始菜单或托盘正常启动。插件会直接调用 Tailscale；如果页面报 `tailscale-permission`，再按下面的管理员方式处理。

**DSH Web**：在普通 Windows PowerShell 中启动；遇到权限错误时再改用管理员 PowerShell。

Windows 上 `tailscale serve` 的权限取决于 Tailscale 版本和安装方式。可以先在普通 PowerShell 里执行 `tailscale serve status` 测试；如果写规则时报 `access denied`，用管理员 PowerShell 执行同样的命令，或先手动添加规则再启动 DSH。

如果 Tailscale 安装在非标准目录，插件可能找不到 `tailscale.exe`。二选一：

1. 设置用户环境变量，然后**完全退出并重新启动 DSH Desktop**：

```powershell
[Environment]::SetEnvironmentVariable(
  'DSH_MOBILE_TAILSCALE_BIN',
  'C:\Program Files\Tailscale\tailscale.exe',
  'User'
)
```

2. 打开 **Settings → DSH 移动端**，在“环境”卡片的“Tailscale 路径”输入框里填入 `tailscale.exe` 的完整路径并保存。

也可以直接在插件行配置 `tailscaleBin`。插件页面的环境卡片会显示实际使用的路径和错误原因。

### WSL

插件在 **DSH 所在的环境**里执行 `tailscale` 命令。

- 如果 DSH 运行在 WSL，请在 WSL 内安装 Linux 版 Tailscale、登录 tailnet，并按 Linux 的方式执行一次 `sudo tailscale set --operator=$USER`。
- 如果 Tailscale 只安装在 Windows，WSL 里没有 `tailscale` 命令，插件会报告 `tailscale-missing`，也不会自动写 Serve 规则。
- 在这种组合下，可以在 Windows PowerShell 里手动 Serve 到 WSL 的 DSH 端口；具体命令和限制见 [安装文档的 WSL 章节](docs/install.md#wsl)。
- 需要 App 扫码、永久入口和通知时，在 WSL 内安装并登录 Tailscale，或把 DSH 放到 Windows 上运行。

## 打开插件页面

重启 DSH 后打开 **Settings → DSH 移动端**。

插件会：

- 自动探测 tailnet 域名；
- 把域名写入当前 profile 的 `connection.trustedHosts`，之后启动直接使用已写入的配置；
- 为 helper 和每个 DSH 实例分配 HTTPS 端口并写入 Tailscale Serve；
- 显示每个实例的永久入口、二维码和直达链接。

如果页面提示 `trusted-host-missing` 或 `tailscale-permission`，按页面上的提示重试；也可以关闭自动写入，改为手动配置。细节见 [安装与配置](docs/install.md)。

## 手机浏览器使用

1. 手机连接 Tailscale，登录同一账号。
2. 在电脑上打开 **Settings → DSH 移动端**，找到实例卡片。
3. 用手机相机扫描永久入口二维码，或复制永久入口链接发送到手机。
4. 打开后把永久入口保存为书签或添加到主屏幕。DSH 重启后入口仍然有效。

永久入口不包含 DSH 的临时 token；helper 会在打开时自动换到当前有效 token。

## App 内下载

DSH 页面里的“下载”动作在 App 内会保存到手机的“下载”目录：

- Android 10 及以上通过系统媒体库保存，不需要额外权限；
- Android 8/9 首次启动会请求存储权限；拒绝后文件会保存到应用自己的下载目录，并提示实际路径；
- 文件名会去掉路径和非法字符，重名时在扩展名前追加序号；
- 单个文件上限 1 GB，最多同时下载 4 个文件。

文本预览右上角目前仍然只有“打开方式”，没有单独的下载按钮；下载入口在文件的上下文菜单或 DSH 原有的下载动作里。需要给预览工具栏增加“下载到手机”按钮时，按 [下载方案](docs/mobile-download-plan.md) 中的后续方案处理。

## 安装 Android App

1. 获取签名的 release APK（`DSHMobile-<version>-release.apk`）。如果拿到的是源码，构建与签名步骤见 [安装文档](docs/install.md#构建-android-app)。
2. 在手机上安装 APK，打开 DSH Mobile。
3. 点“添加机器”，扫描插件卡片上的永久入口二维码。
4. 回到仪表盘，点实例即可在 App 内打开；顶部“浏览器”按钮可随时改用系统浏览器。

如果要在 App 退到后台后及时收到会话通知，请在 App 设置页的“后台通知”卡片里点“允许后台运行”，并在国产系统的应用设置中允许自启动和后台运行。

0.2.2 让 App 退到后台后保持事件连接：会话完成或异常结束时会立即发出系统通知，不再等打开 App 才补发。后台会显示一条低优先级的“后台通知监听中”，设置页增加了电池优化入口和启动失败提示。后台通知需要允许忽略电池优化，国产系统还需要允许自启动和后台运行。

0.2.1 修复 App 内右侧边栏终端不能上下滑动查看历史的问题，并给整屏对话框增加视口兜底：设置页再遇到布局视口异常时，会用窗口像素尺寸铺满屏幕，而不是点击后没有任何可见变化。请优先使用 0.2.1 或更高版本。

0.2.0 让 App 内的 DSH 下载真正保存到手机“下载”目录：图片、文件等使用 `blob:` 地址的下载会分块写入，普通 HTTP 下载继续交给系统下载管理器。Android 8/9 首次会请求存储权限；Android 10 及以上使用系统媒体库，不需要权限。单文件上限 1 GB。

0.1.9 让打开实例时的加载层跟随系统深浅色主题；仪表盘在进入页面和 App 回到前台时立即刷新设备状态，并去掉实例离线的额外通知和重复的连接提示。

0.1.8 修复了 App 内下拉菜单只显示一条细边、工作区选择窗口只剩遮罩的问题：页面改为在 WebView 完成布局后再加载，并把 `100vh`/`100dvh` 统一换算成由 `window.innerHeight` 得到的像素变量。右侧边栏里的图片、PDF 等预览现在可以用双指缩放，缩放只作用于文档本身，不缩放整个页面。

0.1.7 修复了部分 Android 16 + WebView 158 设备把页面 `100%` 高度计算为 0 导致的白屏，并调整了系统返回键、顶栏高度和首屏加载。

App 需要 Tailscale 处于连接状态。如果仪表盘显示不可达，先在手机浏览器里打开永久入口，确认网络和证书正常。

## 遇到问题

- App 内打开后白屏：先看页面底部的诊断卡片；上面会显示 WebView 版本和控制台错误。也可以点顶部“浏览器”直接打开。
- App 内下拉菜单只剩细边、工作区选择窗口只剩遮罩：先更新 Android System WebView 到 Chrome 125 或更高版本；仍不正常时看页面底部诊断卡片，或用顶部“浏览器”打开。
- 401、403、证书错误、helper 或 Serve 失败：见 [排障](docs/troubleshooting.md)。
- 永久入口和 token 的关系：见 [访问链接与 token](docs/access-and-token.md)。

## 更多文档

安装细节、token、排障、架构和开发笔记都在 [文档索引](docs/README.md)。常用的直接入口：

- [安装与配置](docs/install.md)
- [访问链接与 token](docs/access-and-token.md)
- [排障](docs/troubleshooting.md)
