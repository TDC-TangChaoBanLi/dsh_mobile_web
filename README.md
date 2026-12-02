# DSH Mobile

把本机 DSH 通过 Tailscale 私有网络发布给手机浏览器和 Android App。插件负责 Tailscale Serve、访问链接和 helper；手机端只读取状态、打开页面和接收通知。

## 开始前

- 电脑已安装 DSH，版本在 `>=0.2.2-rc.5 <0.3.0` 范围内。
- 电脑和手机使用同一个 Tailscale 账号。
- 手机是 Android 8.0 或更高版本。

## 整体流程

1. 电脑安装 Tailscale 并登录。
2. 在 Tailscale 控制台开启 MagicDNS 和 HTTPS 证书。
3. 给 DSH 安装 DSH Mobile 插件。
4. 打开 DSH 的 **Settings → DSH 移动端**，确认没有红色错误。
5. 手机安装 Tailscale 和 DSH Mobile，扫描 DSH 设置里的二维码配对。
6. 设置电池优化和通知权限，保证后台能收到通知。

详细步骤见 [安装与配置](docs/install.md)。

## 第一步：电脑安装 Tailscale

### Windows 桌面版

1. 打开 <https://tailscale.com/download/windows>，下载并安装。
2. 在系统托盘打开 Tailscale，登录与手机相同的账号。
3. 托盘显示 **Connected** 即可。

### Linux

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
sudo tailscale set --operator=$USER
tailscale status
```

`tailscale up` 会给出登录链接，用与手机相同的账号登录；`tailscale status` 显示 `Running` 或 `Connected` 即可。

### WSL

在 **WSL 终端**执行与 Linux 相同的命令：

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
sudo tailscale set --operator=$USER
tailscale status
```

插件在 DSH 所在环境执行 `tailscale`，所以 DSH 在 WSL 就要把 Tailscale 装在 WSL 里。如果 Tailscale 只装在 Windows，普通用户建议直接使用 Windows 桌面版 DSH；高级方案见 [开发与高级部署](docs/development.md#wsl)。

三个系统安装完成后，都继续第二步配置 Tailscale 控制台。

## 第二步：配置 Tailscale 控制台

MagicDNS 和 HTTPS 证书都在 **DNS** 页面，不在 **Settings** 页面。

1. 打开 <https://login.tailscale.com/admin/dns>，在 **MagicDNS** 区域开启开关并保存。
2. 在同一页面的 **HTTPS Certificates** 区域点 **Enable HTTPS**，按提示确认。
3. 打开 <https://login.tailscale.com/admin/machines>，确认运行 DSH 的电脑在线，并记下它的 **DNS name**，形如 `desktop.tailxxxx.ts.net`。

如果自定义过访问控制，还要在 <https://login.tailscale.com/admin/acls> 确认手机可以访问电脑和实际使用的端口；默认 allow all 不需要修改。完整步骤见 [安装文档](docs/install.md#二配置-tailscale-控制台)。

## 第三步：安装 DSH 插件

插件仓库地址：

```text
github:TDC-TangChaoBanLi/dsh_mobile_plugin
```

不要使用总仓库 `dsh_mobile_web` 的地址。

### Windows 桌面版（不需要 pnpm）

1. 打开 DSH Desktop。
2. 进入 **插件（Plugins）→ 添加插件（Add plugin）→ Git 仓库**。
3. 粘贴 `github:TDC-TangChaoBanLi/dsh_mobile_plugin`，确认添加。
4. 重启 DSH Desktop。

Windows 桌面版实测不需要单独安装 pnpm。

### Linux 和 WSL（需要 pnpm）

先安装 pnpm 10：

```bash
node --version
npm install -g pnpm@10
pnpm --version
```

没有 npm 时，也可以用 corepack：

```bash
corepack enable
corepack prepare pnpm@10 --activate
```

安装插件并重启 DSH：

```bash
dsh plugin --profile web add "github:TDC-TangChaoBanLi/dsh_mobile_plugin"
```

如果使用 DSH Desktop，在界面 **插件 → 添加插件** 中粘贴同一个地址，但系统里仍然需要 pnpm。

## 第四步：检查电脑端是否正常

打开 DSH，进入 **Settings → DSH 移动端**：

- “接入状态”没有红色错误，显示“全部就绪”；
- 实例卡片能看到“永久入口”和二维码；
- helper 卡片显示运行中。

出现红色错误时，先按页面提示处理：

| 页面提示 | 处理 |
| --- | --- |
| 找不到 Tailscale | 在 DSH 所在系统安装并登录 Tailscale；WSL 要装在 WSL 里 |
| 没有操作员权限 | Linux/WSL 执行 `sudo tailscale set --operator=$USER`；Windows 用管理员 PowerShell 重试 |
| 未启用 HTTPS 证书 / 缺少 tailnet DNS 名称 | 控制台 DNS 页面开启 MagicDNS 和 HTTPS Certificates |
| 未信任 tailnet 域名 | 点“自动写入 trusted-host”，按提示重启 DSH |
| helper 未运行 | 点“重启 helper”；仍失败时查看 `helper.log` |

处理完点“重新检测”，必要时点“重建 Serve 映射”。详细的错误说明见 [安装文档](docs/install.md#四检查电脑端是否正常) 和 [排障](docs/troubleshooting.md)。

## 第五步：手机 App 扫码连接

1. 手机安装 Tailscale：<https://tailscale.com/download/android>，登录与电脑相同的账号并打开 VPN。
2. 从 [GitHub Releases](https://github.com/TDC-TangChaoBanLi/dsh_mobile_web/releases) 下载最新 APK 并安装 DSH Mobile；系统提示未知来源时按提示允许。
3. 电脑打开 DSH 的 **Settings → DSH 移动端**，找到实例卡片里的“永久入口”二维码。
4. 手机打开 DSH Mobile，点“添加机器”，允许相机，扫描电脑上的二维码。
5. 扫不到时点“从剪贴板粘贴”，把电脑上的永久入口复制到手机，再点“连接”。
6. 配对后回到仪表盘，点实例进入 DSH 页面；顶部“浏览器”按钮可以改用系统浏览器。

如果手机 Tailscale 开启了“按应用代理”，确认 DSH Mobile 在允许列表里。手机 WebView 建议 Chrome 125 或更高，否则下拉菜单可能不可用。

## 第六步：保证能收到通知

**手机系统设置：**

- Tailscale：电池设为“不限制 / 忽略电池优化”，允许后台活动，必要时打开“始终开启 VPN”；
- DSH Mobile：允许通知，电池设为“不限制 / 忽略电池优化”；
- 国产系统（MagicOS、MIUI、ColorOS 等）还要在“应用启动管理”里允许自启动、关联启动和后台活动，省电策略设为“无限制”；
- 锁定最近任务只能防止手动清理，不能代替这些设置。

**DSH Mobile 内设置：**

1. 打开 **设置 → 后台通知**。
2. 点“允许后台运行”，在系统对话框里允许忽略电池优化。
3. 确认“通知总开关”“会话完成”“会话异常结束”“等待你处理时提醒”都已打开。
4. 退到后台后，通知栏应出现“后台通知监听中”。

**电脑端：** DSH 保持运行，helper 正常，Tailscale 保持 Connected，DSH 设置页没有红色错误。

测试：让一个会话执行需要一点时间的任务，锁屏等待通知；点击通知应打开对应实例。十几分钟才收到一次说明后台实时连接没有生效，按 [排障](docs/troubleshooting.md#app-在后台收不到通知) 检查。

## 常见问题

- App 内白屏：更新 Android System WebView，或看页面底部诊断、点顶部浏览器。
- 401、403、证书错误：见 [排障](docs/troubleshooting.md)。
- 实例返回后仍重新加载：确认 **设置 → 访问 → 保留后台页面** 不是 0；旋转屏幕或进程被回收后重新加载是正常的。
- 二维码扫不到：检查相机权限，或改用“从剪贴板粘贴”。

## 更多文档

- [安装与配置](docs/install.md)：每一步的详细说明。
- [排障](docs/troubleshooting.md)：白屏、401/403、证书、通知和连接问题。
- [访问链接与 token](docs/access-and-token.md)：永久入口和 token 的关系。
- [开发与高级部署](docs/development.md)：源码克隆、构建签名、容器、手动 Serve 和插件配置。
- [文档索引](docs/README.md)。
