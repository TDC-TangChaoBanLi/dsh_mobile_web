# DSH Mobile

把电脑上的 DSH 通过 Tailscale 私有网络发布给手机浏览器和 Android App。插件负责 Tailscale Serve、访问链接和内置 helper；手机端只读取状态、打开页面和接收通知。

## 原理

可以记成：**1 个内置网关（内含 helper）+ N 个 DSH**。DSH 和网关只监听回环地址，手机通过 Tailscale 或公网入口先到网关，再由网关按 `/dsh/vN` 路径转发。

| 名称 | 默认值 | 作用 |
| --- | --- | --- |
| `p_dsh` | 3080 | DSH Web 实际监听端口 |
| `p_gateway` | 39770 | 内置网关端口，统一认证和路径转发 |
| `p_public` | 由入口决定 | Tailscale Serve/Funnel、Cloudflare、TryCloudflare 或 frp 的公网 HTTPS 端口 |

```text
手机 App / 浏览器
   │ HTTPS
   ▼
Tailscale Serve/Funnel 或 Cloudflare/frp/TryCloudflare
   │ 只转发到一个本地端口
   ▼
内置网关（Basic Auth）
   ├─ /dsh/p/*  -> helper
   ├─ /dsh/v1/*    -> DSH 实例 1
   └─ /dsh/v2/*    -> DSH 实例 2
```

- `v1` 是第一个固定实例，`v2`、`v3` 依次分配；helper 固定在 `/dsh/p`，由网关进程内置。
- Tailscale Funnel 只开放 `443`、`8443`、`10000` 三个端口，插件需要占用其中一个，剩下两个可以给其他服务。
- 网关没运行或没设置密码时，所有公网入口默认不可用。
- 公网暴露有风险：密码可能被爆破，带宽可能被 DDoS 打满，永久链接和 token 也可能从日志或截图泄露。上线前请读 [公网暴露安全说明](docs/public-exposure-security.md)。
- 网关密码只在每台手机首次添加时输入一次，App 会加密保存，不需要每次复制。

公网接入的完整步骤、网关配置和各入口示例见 [公网接入](docs/public-access.md)；端口和地址的固定名称见 [端口与地址名称](docs/ports-and-urls.md)。

## 仓库与下载

| 内容 | 地址 |
| --- | --- |
| 主仓库 | <https://github.com/TDC-TangChaoBanLi/dsh_mobile_web> |
| 插件仓库 | <https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin> |
| Android App 源码 | <https://github.com/TDC-TangChaoBanLi/dsh_mobile_app> |
| Android App 下载 | <https://github.com/TDC-TangChaoBanLi/dsh_mobile_web/releases> |

插件安装地址固定用 `github:TDC-TangChaoBanLi/dsh_mobile_plugin`，不要使用主仓库地址。

## 开始前

- 电脑已安装 DSH，版本在 `>=0.2.2-rc.5 <0.3.0` 范围内。
- 插件会自动启动内置网关，不需要额外安装 Caddy、nginx 或其他反向代理。
- 使用 Tailscale 内网访问时，电脑和手机使用同一个 Tailscale 账号。
- 手机是 Android 8.0 或更高版本。
- Linux 和 WSL 安装插件需要 Node.js 22 或更高，以及 pnpm 10；Windows 桌面版通过插件界面安装时不需要单独安装 pnpm。

## 整体流程

1. 电脑安装 Tailscale 并登录。
2. 在 Tailscale 控制台开启 MagicDNS 和 HTTPS 证书。
3. 给 DSH 安装 DSH Mobile 插件。
4. 打开 DSH 的 **Settings → DSH 移动端**，确认没有红色错误。
5. 手机安装 Tailscale 和 DSH Mobile，扫描 DSH 设置里的二维码配对。
6. 设置电池优化和通知权限。

## 一、电脑安装 Tailscale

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

### Linux 容器

推荐让容器使用**宿主机**的 Tailscale。宿主机先确认：

```bash
tailscale status
ls -l /var/run/tailscale/tailscaled.sock
```

以 rootful Podman 或 Docker 启动容器，共享宿主机网络，并挂载 Tailscale 的 socket 和命令行工具：

```bash
sudo podman run -d --name dsh-ubuntu \
  --network host \
  --security-opt label=disable \
  -v /var/run/tailscale/tailscaled.sock:/var/run/tailscale/tailscaled.sock \
  -v /usr/bin/tailscale:/usr/local/bin/tailscale:ro \
  -v dsh-ubuntu-home:/root \
  ubuntu:24.04
```

Docker 把 `podman` 换成 `docker` 即可。进入容器后用 `tailscale status` 和 `tailscale serve status` 验证；能看到宿主机的 tailnet 和 Serve 规则就说明配置成功。容器以 root 运行最简单；rootless 需要额外处理 socket 权限。

宿主机和容器不能都使用 3080；容器里的 DSH 改用 3081 等端口。bridge 网络或容器内单独安装 Tailscale 的情况见 [开发与高级部署](docs/development.md#linux-容器)。

### WSL

插件在 DSH 所在环境执行 `tailscale`，所以有两种用法。

方案 A（推荐）：在 WSL 里安装 Tailscale，插件可以自动探测和写入 Serve/Funnel 规则。

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
sudo tailscale set --operator=$USER
tailscale status
```

方案 B：Tailscale 只在 Windows 宿主机。这时 WSL 里没有 `tailscale` 命令，插件无法自动写规则，但也不需要为网关和 DSH 各写一条规则；只需要在 Windows 上写一条指向内置网关的规则：

```powershell
& "C:\Program Files\Tailscale\tailscale.exe" serve --bg --https=443 http://127.0.0.1:39770
```

Windows 必须能访问 WSL 的 `127.0.0.1:39770`。先在 Windows PowerShell 执行 `curl.exe -i http://127.0.0.1:39770/__dsh_gateway/healthz`，返回 401 才说明通了。使用 Funnel 时把 `serve` 换成 `funnel --yes`，端口只能是 443、8443 或 10000。手机访问 Windows 节点的 tailnet 主机名；同一台电脑同时出现 Windows 和 WSL 两个 Tailscale 节点是正常的。

## 二、配置 Tailscale 控制台

MagicDNS 和 HTTPS 证书都在 **DNS** 页面，不在 **Settings** 页面。

1. 打开 <https://login.tailscale.com/admin/dns>，在 **MagicDNS** 区域开启开关并保存。
2. 在同一页面的 **HTTPS Certificates** 区域点 **Enable HTTPS**，按提示确认。
3. 打开 <https://login.tailscale.com/admin/machines>，确认运行 DSH 的电脑在线，并记下它的 **DNS name**，形如 `desktop.tailxxxx.ts.net`。

如果自定义过访问控制，还要在 <https://login.tailscale.com/admin/acls> 确认手机可以访问电脑和实际使用的端口；默认 allow all 不需要修改。

## 三、安装 DSH 插件

### Windows 桌面版

1. 打开 DSH Desktop。
2. 进入 **插件（Plugins）→ 添加插件（Add plugin）→ Git 仓库**。
3. 粘贴 `github:TDC-TangChaoBanLi/dsh_mobile_plugin`，确认添加。
4. 重启 DSH Desktop。

如果页面提示找不到 Tailscale，在 **环境** 卡片的“Tailscale 路径”填写 `C:\Program Files\Tailscale\tailscale.exe` 并保存，然后重启 DSH Desktop。

### Linux 和 WSL

```bash
node --version
npm install -g pnpm@10
dsh plugin --profile web add "github:TDC-TangChaoBanLi/dsh_mobile_plugin"
```

Node.js 需要 22 或更高。没有 npm 时可以用 `corepack enable` 和 `corepack prepare pnpm@10 --activate`。安装后重启 DSH。

### Linux 容器

在容器内按 Linux 步骤安装 Node.js、pnpm 和插件。前提是容器里的 `tailscale status` 能访问宿主机的 Tailscale；否则先回到容器安装部分。

## 四、检查电脑端

打开 DSH，进入 **Settings → DSH 移动端**：

- “接入状态”没有红色错误，显示“全部就绪”；
- 实例卡片能看到“永久入口”和二维码；
- 网关进程卡片（内置 helper）显示运行中。

常见错误：

| 页面提示 | 处理 |
| --- | --- |
| 找不到 Tailscale | 在 DSH 所在系统安装并登录 Tailscale；WSL 要装在 WSL 里 |
| 没有操作员权限 | Linux/WSL 执行 `sudo tailscale set --operator=$USER`；Windows 用管理员 PowerShell 重试 |
| 未启用 HTTPS 证书 / 缺少 tailnet DNS 名称 | 控制台 DNS 页面开启 MagicDNS 和 HTTPS Certificates |
| 未信任 tailnet 域名 | 点“自动写入 trusted-host”，按提示重启 DSH |
| 网关未运行或无响应 | 点“重启网关”；仍失败时查看 `gateway.log` |

处理完点“重新检测”，必要时点“重建 Serve 映射”。Windows 权限不足时的管理员命令见 [安装与配置](docs/install.md#三安装-dsh-插件)；详细错误说明见 [安装与配置](docs/install.md#四检查电脑端是否正常) 和 [排障](docs/troubleshooting.md)。

## 五、网关与公网入口

所有入口都先到本机内置网关：

```text
https://<入口>/dsh/v1/        -> DSH 实例 1
https://<入口>/dsh/p/...   -> helper
https://<入口>/dsh/v2/        -> DSH 实例 2
```

- 在 **设置 → DSH 移动端 →内置网关** 设置用户名和密码，保存并重载。密码只能在服务器本机通过回环地址修改；公网入口和 App 不能改服务器密码。
-内置网关未运行或密码未设置时，入口不可用；页面会显示具体原因。
- Tailscale 内网用 `tailscale serve --bg --https=443 http://127.0.0.1:39770`。
- Tailscale Funnel 用 `tailscale funnel --bg --yes --https=8443 http://127.0.0.1:39770`；Funnel 只支持 443、8443、10000 三个端口。
- Cloudflare、TryCloudflare、frp 都只需要一个域名/隧道指向 `http://127.0.0.1:39770`；完整示例见 [公网接入](docs/public-access.md)。

## 六、手机 App 扫码连接

1. 使用 Tailscale 内网入口时，手机安装 Tailscale：<https://tailscale.com/download/android>，登录与电脑相同的账号并打开 VPN；只用公网入口时不需要。
2. 从 [主仓库 Releases](https://github.com/TDC-TangChaoBanLi/dsh_mobile_web/releases) 下载最新 APK 并安装 DSH Mobile；系统提示未知来源时按提示允许。
3. 电脑打开 DSH 的 **Settings → DSH 移动端**，先在“内置网关”设置用户名和密码，再找到实例卡片里的“永久入口”二维码。
4. 手机打开 DSH Mobile，点“添加机器”，允许相机，扫描二维码。
5. 第一次连接会要求输入网关密码；输入一次后 App 会加密保存，之后自动认证。
6. 扫不到时点“从剪贴板粘贴”，把电脑上的永久入口复制到手机，再点“连接”。
7. 配对后回到仪表盘，点实例进入 DSH 页面；顶部“浏览器”按钮可以改用系统浏览器。机器管理页可以切换已扫过的入口，不需要重新扫码。

如果手机 Tailscale 开启了“按应用代理”，确认 DSH Mobile 在允许列表里。手机 WebView 建议 Chrome 125 或更高，否则下拉菜单可能不可用。

## 七、保证能收到通知

**手机系统设置：**

- Tailscale：电池设为“不限制 / 忽略电池优化”，允许后台活动，必要时打开“始终开启 VPN”；
- DSH Mobile：允许通知，电池设为“不限制 / 忽略电池优化”；
- 国产系统（MagicOS、MIUI、ColorOS 等）还要在“应用启动管理”里允许自启动、关联启动和后台活动，省电策略设为“无限制”。

**DSH Mobile 内设置：**

1. 打开 **设置 → 后台通知**。
2. 点“允许后台运行”，在系统对话框里允许忽略电池优化。
3. 确认“通知总开关”“会话完成”“会话异常结束”“等待你处理时提醒”都已打开。
4. 退到后台后，通知栏应出现“后台通知监听中”。

电脑端保持 DSH 和内置网关运行；使用 Tailscale 入口时保持 Tailscale Connected；设置页没有红色错误。测试时让会话执行一个需要一点时间的任务，锁屏等待通知；十几分钟才收到一次说明后台实时连接没有生效，按 [排障](docs/troubleshooting.md#app-在后台收不到通知) 检查。

## 常见问题

- **App 内白屏**：更新 Android System WebView，或看页面底部诊断、点顶部浏览器。
- **401、403、证书错误**：见 [排障](docs/troubleshooting.md)。
- **电脑浏览器打不开 tailnet 地址**：先临时关闭 VPN/代理重试；必须保留代理时，把 `*.ts.net` 或具体主机名设为直连（DIRECT），支持按 IP 分流时把 `100.64.0.0/10` 也设为直连，或在浏览器“不使用代理”列表中加入该地址。详见 [排障](docs/troubleshooting.md#电脑打不开-tailnet-地址)。
- **实例返回后仍重新加载**：确认 **设置 → 访问 → 保留后台页面** 不是 0；旋转屏幕或进程被回收后重新加载是正常的。
- **插件更新**：在 DSH 插件管理器里更新或重新安装插件，然后重启 DSH。
- **二维码扫不到**：检查相机权限，或改用“从剪贴板粘贴”。
- **iPhone 能用吗**：目前只提供 Android App；手机浏览器可以通过永久入口访问 DSH，但没有 App 的配对和后台通知。

## 更多文档

- [安装与配置](docs/install.md)：Windows、Linux、容器、WSL、内置网关和手机连接的完整步骤。
- [插件说明](https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin/blob/main/docs/DETAIL.md)：原理、单端口路径、内置网关、插件功能、各平台教程和安全模型。
- [排障](docs/troubleshooting.md)：白屏、401/403、证书、通知和连接问题。
- [访问链接与 token](docs/access-and-token.md)：永久入口和 token 的关系。
- [单端口公网接入](docs/public-access.md)：内置网关、Basic Auth、Tailscale/Cloudflare/TryCloudflare/frp。
- [公网暴露安全说明](docs/public-exposure-security.md)：风险、隐藏安全配置、密码锁定、限流熔断、安全告警和永久入口更换。
- [开发与高级部署](docs/development.md)：源码克隆、构建签名、容器高级网络和网关。
- [文档索引](docs/README.md)。
