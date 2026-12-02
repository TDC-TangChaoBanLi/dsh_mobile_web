# 安装与配置

本页面向普通用户，按顺序完成电脑、手机和通知的配置。源码克隆、构建签名、容器和手动 Serve 等高级内容见 [开发与高级部署](development.md)。

## 整体流程

1. 电脑安装 Tailscale，登录与手机相同的账号。
2. 在 Tailscale 控制台开启 MagicDNS 和 HTTPS 证书。
3. 给 DSH 安装 DSH Mobile 插件。
4. 打开 DSH 的 **Settings → DSH 移动端**，确认没有红色错误。
5. 手机安装 Tailscale 和 DSH Mobile，扫描 DSH 设置里的二维码配对。
6. 设置手机和 App 的电池优化、通知权限，保证后台能收到通知。

## 一、电脑安装 Tailscale

### Windows 桌面版

1. 打开 <https://tailscale.com/download/windows>，下载并安装 Tailscale。
2. 安装完成后在系统托盘打开 Tailscale，点登录；浏览器会打开 Tailscale 登录页。
3. 用你准备在手机上使用的同一个账号登录。
4. 托盘里的 Tailscale 显示 **Connected** 即可。

### Linux

1. 打开 <https://tailscale.com/download/linux> 查看发行版说明。大多数发行版可以直接用官方脚本安装：

```bash
curl -fsSL https://tailscale.com/install.sh | sh
```

2. 登录并连接：

```bash
sudo tailscale up
```

终端会给出一个登录链接，点开后用与手机相同的 Tailscale 账号登录。

3. 允许当前用户操作 Serve（插件写规则需要）：

```bash
sudo tailscale set --operator=$USER
```

4. 确认状态：

```bash
tailscale status
```

看到 `Running` 或 `Connected` 即可。

### WSL

插件在 **DSH 所在的环境**里执行 `tailscale`。DSH 在 WSL，就要在 WSL 里安装 Tailscale。

1. 在 **WSL 终端**执行与 Linux 相同的命令：

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
sudo tailscale set --operator=$USER
tailscale status
```

2. 如果 `tailscale up` 提示 tailscaled 没有运行，先按提示启动 tailscaled；如果 WSL 没启用 systemd，启用后重试。
3. 确认 `tailscale status` 显示 `Running` 或 `Connected`。
4. 如果 Tailscale 只装在 Windows、WSL 里没有，插件会提示找不到 Tailscale。普通用户建议直接用 Windows 桌面版 DSH；高级的手动 Serve 方案见 [开发与高级部署](development.md#wsl)。
5. 同一台电脑同时出现 Windows 和 WSL 两个 Tailscale 节点是正常的；手机访问的是 WSL 节点。

三个系统安装完成后，都继续第二步配置 Tailscale 控制台。

## 二、配置 Tailscale 控制台

MagicDNS 和 HTTPS 证书都在 Tailscale 控制台配置。注意这两项都在 **DNS** 页面，不在 **Settings** 页面。

| 要配置 | 控制台位置 | 直达 URL |
| --- | --- | --- |
| MagicDNS | DNS 页面 → MagicDNS | <https://login.tailscale.com/admin/dns> |
| HTTPS 证书 | DNS 页面 → HTTPS Certificates | <https://login.tailscale.com/admin/dns> |
| 机器 DNS 名称、在线状态、密钥过期 | Machines 页面 | <https://login.tailscale.com/admin/machines> |
| 访问控制（只有自定义过 ACL 才需要） | Access controls 页面 | <https://login.tailscale.com/admin/acls> |

步骤：

1. 打开 <https://login.tailscale.com/admin>，用与手机、电脑相同的 Tailscale 账号登录。顶部导航通常有 **Machines**、**Access controls**、**DNS**、**Settings**；不同版本文字可能略有变化，找不到时直接用上表的直达 URL。
2. 打开 <https://login.tailscale.com/admin/dns>，在 **MagicDNS** 区域确认开关已打开。没有打开时打开它；页面有 **Save** 按钮时点保存。
3. 在同一个页面找到 **HTTPS Certificates**，点 **Enable HTTPS**（有的版本显示 **Enable HTTPS...**），按提示确认。
   - 按钮灰色或提示需要 MagicDNS 时，先完成第 2 步，等几秒再刷新。
   - 启用后，Tailscale 才能为 `<机器名>.<tailnet>.ts.net` 签发证书；首次访问可能需要几秒钟。
4. 打开 <https://login.tailscale.com/admin/machines>，找到运行 DSH 的机器：
   - 确认状态是 **Connected**；
   - 点开机器，找到 **DNS name**，形如 `desktop.tailxxxx.ts.net`。这个名称就是文档里的 `<tailnet-host>`；
   - 如果显示密钥过期，按页面提示重新登录或为该机器关闭密钥过期。
5. （可选）如果 tailnet 自定义过访问控制，打开 <https://login.tailscale.com/admin/acls>，确认手机设备和 DSH 主机之间允许访问 443、8443 或实际使用的 Serve 端口。默认 allow all 不需要修改。
6. 回到 DSH 的 **Settings → DSH 移动端**，点“重新检测”；入口还没有生成时再点“重建 Serve 映射”。

在电脑上核对：

```bash
tailscale status
tailscale cert <你的 tailnet 主机名>
```

`tailscale status` 能读到 DNSName，`tailscale cert` 能签发证书，说明 MagicDNS 和 HTTPS 已经生效。

## 三、安装 DSH 插件

必须使用插件仓库地址：

```text
github:TDC-TangChaoBanLi/dsh_mobile_plugin
```

不要使用总仓库 `dsh_mobile_web` 的地址，它的根目录不是插件包。

### Windows 桌面版

Windows 桌面版实测不需要单独安装 pnpm。

1. 打开 DSH Desktop。
2. 进入 **插件（Plugins）→ 添加插件（Add plugin）→ Git 仓库**。
3. 粘贴 `github:TDC-TangChaoBanLi/dsh_mobile_plugin`，确认添加。
4. 添加完成后重启 DSH Desktop。
5. 打开 **Settings → DSH 移动端**。

### Linux

Linux 的 DSH 插件管理器需要 pnpm 10。先确认 Node.js 是 22 或更高：

```bash
node --version
npm install -g pnpm@10
pnpm --version
```

没有 npm 时，也可以用 Node 自带的 corepack：

```bash
corepack enable
corepack prepare pnpm@10 --activate
```

安装插件：

```bash
dsh plugin --profile web add "github:TDC-TangChaoBanLi/dsh_mobile_plugin"
```

然后重启 DSH，打开 **Settings → DSH 移动端**。

如果使用 Linux 上的 DSH Desktop，可以在界面的 **插件 → 添加插件** 里粘贴同一个地址；系统里同样需要 pnpm。

### WSL

1. 在 WSL 终端确认 Node.js 22 或更高，并按上面的 Linux 步骤安装 pnpm 10。
2. 在 WSL 终端执行：

```bash
dsh plugin --profile web add "github:TDC-TangChaoBanLi/dsh_mobile_plugin"
```

3. 重启 WSL 里的 `dsh web`。
4. 打开 DSH 的 **Settings → DSH 移动端**。

### 安装后

插件安装完成后重启 DSH，进入 **Settings → DSH 移动端**，按下一节检查。

## 四、检查电脑端是否正常

1. 打开 DSH，进入 **Settings → DSH 移动端**。
2. 看“接入状态”：
   - 显示“全部就绪”，或没有红色错误；
   - 实例卡片能看到“永久入口”和二维码；
   - helper 卡片显示运行中。
3. 出现红色错误时，按页面提示处理：

| 页面提示（关键字） | 处理 |
| --- | --- |
| 找不到 Tailscale / `tailscale-missing` | 在 DSH 所在系统安装并登录 Tailscale；WSL 必须装在 WSL 里 |
| 没有操作员权限 / `tailscale-permission` | Linux/WSL 执行 `sudo tailscale set --operator=$USER`；Windows 可改用管理员 PowerShell 重试 |
| 未启用 HTTPS 证书 / `tailscale-https-disabled` | 控制台 DNS 页面开启 MagicDNS 和 HTTPS Certificates |
| 缺少 tailnet DNS 名称 / `tailnet-dns-missing` | 在控制台开启 MagicDNS，确认电脑上的 Tailscale 已登录 |
| 未信任 tailnet 域名 / `trusted-host-missing` | 点“自动写入 trusted-host”，按提示重启 DSH |
| helper 未运行 | 点“重启 helper”；仍失败时查看状态目录下的 `helper.log` |
| 机器离线 | 在电脑上启动 Tailscale，确认 `tailscale status` 显示 Running，或托盘显示 Connected |

4. 处理完后点“重新检测”；入口或端口异常时再点“重建 Serve 映射”。
5. 仍有错误时，把页面上的错误文字和 `helper.log` 保留下来，查看 [排障](troubleshooting.md)。

## 五、手机 App 扫码连接

### 准备手机

1. 安装 Tailscale：<https://tailscale.com/download/android> 或手机应用商店；登录与电脑相同的账号，打开 VPN。
2. 安装 DSH Mobile：从 [GitHub Releases](https://github.com/TDC-TangChaoBanLi/dsh_mobile_web/releases) 下载最新 APK 并安装。如果系统提示不允许安装未知来源应用，按提示允许当前浏览器或文件管理器安装。
3. 如果手机 Tailscale 开启了“按应用代理”，确认 DSH Mobile 在允许列表里。

### 在 DSH 设置里找二维码

1. 电脑打开 DSH，进入 **Settings → DSH 移动端**。
2. 找到要连接的实例卡片，里面有“永久入口”二维码。
3. 没有二维码时，先点“重新检测”或“重建 Serve 映射”；仍没有就按上一节检查红色错误。

### 扫码配对

1. 手机打开 DSH Mobile。
2. 点“添加机器”，页面会打开相机扫码。
3. 允许相机权限，扫描电脑上的二维码。
4. 扫不到时点“从剪贴板粘贴”，把电脑上的永久入口复制到手机，再点“连接”。
5. 配对成功后回到仪表盘，点实例进入 DSH 页面；顶部浏览器按钮可以改用系统浏览器。

### 手机要求

- Android 8.0 或更高。
- 系统 WebView 建议 Chrome 125 或更高。低于 94 会白屏；低于 125 时下拉菜单可能不可用，App 会显示诊断提示。

## 六、保证能收到通知

通知依赖手机保持与电脑的事件连接。需要同时设置 Tailscale 和 DSH Mobile 的后台权限。

### 手机系统设置

**Tailscale：**

- 设置 → 应用 → Tailscale → 电池 → 不限制 / 忽略电池优化；
- 允许后台活动；可以在 Tailscale 内打开“始终开启 VPN”，减少断线；
- 国产系统在“应用启动管理”里允许 Tailscale 自启动。

**DSH Mobile：**

- 设置 → 应用 → DSH Mobile → 通知 → 允许；
- 电池 → 不限制 / 忽略电池优化；
- 国产系统（MagicOS、MIUI、ColorOS 等）在“应用启动管理”里允许自启动、关联启动和后台活动，省电策略设为“无限制”；
- 锁定最近任务只能防止手动清理，不能代替上面的设置。

### App 内设置

1. 打开 DSH Mobile → **设置 → 后台通知**。
2. 点“允许后台运行”，在系统对话框里允许忽略电池优化。
3. 确认“通知总开关”“会话完成”“会话异常结束”“等待你处理时提醒”都已打开。
4. 退到后台后，通知栏应出现“后台通知监听中”。没有这条通知说明后台服务没有启动，按页面上的错误提示处理。

### 电脑端

- DSH 保持运行，helper 正常运行；
- Tailscale 保持 Connected；
- DSH 的 **Settings → DSH 移动端**没有红色错误。

### 测试通知

1. 在 DSH 里让会话执行一个需要一点时间的任务，或等待当前会话结束。
2. 把手机锁屏，等待通知。
3. 点击通知应打开对应实例。

如果十几分钟才收到一次，说明实时连接没有生效、WorkManager 兜底在轮询。按 [排障：App 在后台收不到通知](troubleshooting.md#app-在后台收不到通知) 检查。

## 常见问题

- **App 内白屏**：先更新 Android System WebView；看页面底部的诊断卡片，或点顶部“浏览器”改用系统浏览器。
- **401、403、证书错误**：见 [排障](troubleshooting.md)。
- **实例返回后仍重新加载**：打开 **设置 → 访问 → 保留后台页面**，确认不是 0；旋转屏幕或 App 进程被系统回收后重新加载是正常的。
- **插件更新**：在 DSH 插件管理器里更新或重新安装插件，然后重启 DSH。
- **二维码扫不到**：确认相机权限；改用 App 内的“从剪贴板粘贴”，把电脑上的永久入口复制过去。

## 开发与高级部署

源码克隆、本地插件安装、构建签名、容器、手动 Serve、插件配置参考等内容见 [开发与高级部署](development.md)。
