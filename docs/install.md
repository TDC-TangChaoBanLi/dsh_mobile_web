# 安装与配置

本页面向普通用户，按顺序完成电脑、手机和通知的配置。源码克隆、构建签名、容器高级网络和手动 Serve 的更多细节见 [开发与高级部署](development.md)。

## 原理

可以记成：**4 个端口 + 1 个 helper + 1 个 DSH**；整条链路是 **DSH + 本插件 + Tailscale + App**。一台电脑上通常运行 1 个 DSH 实例和 1 个 helper，插件运行在 DSH 进程内。

### 四个端口

| 端口 | 默认值 | 监听位置 | 手机能否直接访问 | 作用 |
| --- | --- | --- | --- | --- |
| DSH 本地端口 | 3080 | 电脑回环地址 | 否 | DSH Web 实际监听的端口 |
| helper 本地端口 | 39765 | 电脑回环地址 | 否 | helper 实际监听的端口；被占用时自动改用空闲端口 |
| 实例 HTTPS 端口（映射后） | 8443 | Tailscale Serve | 是 | 手机访问 DSH 的映射后端口 |
| helper HTTPS 端口（映射后） | 443 | Tailscale Serve | 是 | 手机访问 helper 的映射后端口 |

本地端口只在本机监听，手机不能直接访问；HTTPS 端口由 Tailscale Serve 映射后暴露给 tailnet。两个 HTTPS 端口是**映射后**的端口，不是本地端口，必须不同。

### 数据流

```text
手机 App / 手机浏览器
        │  同一 Tailscale 账号的加密隧道
        ▼
电脑上的 Tailscale Serve
        ├─ https://<tailnet 主机名>:8443  ->  http://127.0.0.1:<DSH 本地端口>
        └─ https://<tailnet 主机名>:443   ->  http://127.0.0.1:<helper 本地端口>
```

各部分作用：

- **DSH**：提供 Web 界面，默认只监听回环地址。
- **插件**：探测 Tailscale、分配端口、写 Serve 规则、记录 token、生成永久入口和二维码。
- **helper**：独立于 DSH 的 Node 进程，负责永久入口跳转、状态和事件流，没有远程写接口。
- **Tailscale**：提供加密隧道和 Serve 端口映射。
- **App**：扫码配对，向 helper 读取 token，用内置 WebView 打开 DSH，并接收通知。

同一台电脑运行多个 DSH 实例时，helper 只有一个；每个实例各有自己的实例 HTTPS 端口。

## 仓库与下载

| 内容 | 地址 |
| --- | --- |
| 主仓库（文档、脚本、集成） | <https://github.com/TDC-TangChaoBanLi/dsh_mobile_web> |
| 插件仓库（DSH 插件与 helper） | <https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin> |
| Android App 源码 | <https://github.com/TDC-TangChaoBanLi/dsh_mobile_app> |
| Android App 下载 | <https://github.com/TDC-TangChaoBanLi/dsh_mobile_web/releases> |

插件安装地址固定使用：

```text
github:TDC-TangChaoBanLi/dsh_mobile_plugin
```

不要使用主仓库地址，主仓库根目录不是插件包。

## 整体流程

1. 电脑安装 Tailscale 并登录。
2. 在 Tailscale 控制台开启 MagicDNS 和 HTTPS 证书。
3. 给 DSH 安装 DSH Mobile 插件。
4. 打开 DSH 的 **Settings → DSH 移动端**，确认没有红色错误。
5. 手机安装 Tailscale 和 DSH Mobile，扫描 DSH 设置里的二维码配对。
6. 设置手机和 App 的电池优化、通知权限。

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

### Linux 容器

容器里运行 DSH 时，先决定 Tailscale 放在哪里。推荐**使用宿主机的 Tailscale**，这样手机仍然访问宿主机这个 tailnet 节点，插件也能正常写 Serve 规则。

宿主机先确认：

```bash
tailscale status
ls -l /var/run/tailscale/tailscaled.sock
```

用 rootful Podman 或 Docker 启动容器，关键是共享宿主机网络，并把 Tailscale 的 socket 和命令行工具挂进容器：

```bash
sudo podman run -d --name dsh-ubuntu \
  --network host \
  --security-opt label=disable \
  -v /var/run/tailscale/tailscaled.sock:/var/run/tailscale/tailscaled.sock \
  -v /usr/bin/tailscale:/usr/local/bin/tailscale:ro \
  -v dsh-ubuntu-home:/root \
  ubuntu:24.04
```

Docker 把 `podman` 换成 `docker` 即可。几个关键点：

- `--network host`：容器和宿主机共用回环地址，Tailscale Serve 的 `http://127.0.0.1:<端口>` 才能到达容器里的 DSH 和 helper。
- `--security-opt label=disable`：Fedora 等启用 SELinux 的系统需要它来访问挂载的 Tailscale socket；只对可信镜像使用。
- `/usr/bin/tailscale` 是常见路径；宿主机先用 `command -v tailscale` 确认，再替换挂载源路径。
- 使用宿主机 socket 时，**不要在容器里执行 `tailscale up`**；容器只是借用宿主机的 Tailscale。
- 容器以 root 运行最简单；rootless 容器需要额外处理 UID 映射和 socket 权限。
- 宿主机和容器不能都使用 3080。宿主机用 3080 时，容器里的 DSH 用 3081 等端口。
- helper 本地端口被占用时会自动换成空闲端口，不需要手动指定。

进入容器：

```bash
sudo podman exec -it dsh-ubuntu bash
```

Docker 把 `podman exec` 换成 `docker exec`。进入容器后验证：

```bash
tailscale status
tailscale serve status
```

能看到宿主机的 tailnet 和现有 Serve 规则，说明配置成功。在容器内安装好 DSH 后，按 Linux 和“三、安装 DSH 插件”的步骤安装 Node.js、pnpm 和插件。

如果容器必须使用 bridge 网络，宿主机上的 Tailscale Serve 无法直接访问容器回环地址，需要发布端口或做转发；见 [开发与高级部署](development.md#不使用-host-网络时)。

也可以让容器自己安装 Tailscale，成为 tailnet 里的另一个节点。这通常需要 `--device /dev/net/tun --cap-add NET_ADMIN` 或 userspace 网络；在容器内启动 tailscaled 并执行 `tailscale up` 登录后，插件按正常 Linux 方式工作。这种方式手机访问容器节点的主机名，配置更复杂，只有确实需要独立节点时才使用。

### WSL

插件在 **DSH 所在的环境**里执行 `tailscale`。DSH 在 WSL，就要在 WSL 里安装 Tailscale；如果 Tailscale 只装在 Windows，需要使用后面的手动配置。

1. 在 **WSL 终端**执行与 Linux 相同的命令：

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
sudo tailscale set --operator=$USER
tailscale status
```

2. 如果 `tailscale up` 提示 tailscaled 没有运行，先按提示启动 tailscaled；如果 WSL 没启用 systemd，启用后重试。
3. 确认 `tailscale status` 显示 `Running` 或 `Connected`。
4. 同一台电脑同时出现 Windows 和 WSL 两个 Tailscale 节点是正常的；手机访问的是 WSL 节点。
5. 如果 Tailscale 只装在 Windows、WSL 里没有，插件会提示找不到 Tailscale。这时使用本文后面的“五、手动配置”：在 Windows PowerShell 为实例和 helper 各写一条 Serve 规则，目标一般是 `127.0.0.1`；如果 Windows 访问不到 WSL 的回环端口，改用 `wsl hostname -I` 得到的地址。手机访问 Windows 节点的 tailnet 主机名。
6. 也可以把 DSH 放到 Windows 上运行，直接使用 Windows 桌面版方案。

以上环境安装完成后，都继续第二步配置 Tailscale 控制台。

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
5. （可选）如果 tailnet 自定义过访问控制，打开 <https://login.tailscale.com/admin/acls>，确认手机设备和 DSH 主机之间允许访问实际使用的 Serve 端口。默认 allow all 不需要修改。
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

如果插件入口没有出现，完全退出 DSH Desktop 再重新打开。如果页面提示找不到 Tailscale，在 **环境** 卡片的“Tailscale 路径”填写 `C:\Program Files\Tailscale\tailscale.exe` 并保存。

如果页面提示权限不足，先记下插件页面显示的 helper HTTPS 端口、实例 HTTPS 端口、helper 本地端口和 DSH 本地端口，关闭 DSH Desktop，在管理员 PowerShell 中执行：

```powershell
& "C:\Program Files\Tailscale\tailscale.exe" serve --bg --https=<helper HTTPS 端口> http://127.0.0.1:<helper 本地端口>
& "C:\Program Files\Tailscale\tailscale.exe" serve --bg --https=<实例 HTTPS 端口> http://127.0.0.1:<DSH 本地端口>
```

端口以插件页面记录的值为准，不要照抄示例。执行完再以普通用户启动 DSH Desktop，点“重新检测”，插件会复用目标匹配的规则。

### Linux 和 WSL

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

### Linux 容器

在容器内按 Linux 的步骤安装 Node.js 22、pnpm 10 和插件。容器必须已经能通过宿主机的 Tailscale 执行 `tailscale status`，否则先回到“一、电脑安装 Tailscale”的容器部分。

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
| helper 未运行或无响应 | 点“重启 helper”；仍失败时查看状态目录下的 `helper.log` |
| 机器离线 | 在电脑上启动 Tailscale，确认 `tailscale status` 显示 Running，或托盘显示 Connected |

4. 处理完后点“重新检测”；入口或端口异常时再点“重建 Serve 映射”。
5. 仍有错误时，把页面上的错误文字和 `helper.log` 保留下来，查看 [排障](troubleshooting.md)。

### 电脑浏览器打不开 tailnet 地址

如果电脑上的浏览器打不开 `https://<tailnet-host>:<端口>` 或永久入口，但 `tailscale status` 显示 `Running` 或 `Connected`，先检查 VPN/代理：

1. 临时关闭系统 VPN/代理，刷新浏览器。
2. 必须保留代理时，在代理软件里把 `*.ts.net` 或具体的 `<tailnet-host>` 设为直连；支持按 IP 分流时，把 `100.64.0.0/10` 也设为直连。
3. 浏览器有独立代理设置时，在“不使用代理”列表中加入该地址；Chrome/Edge 一般跟随系统代理。
4. 改完后重启浏览器，必要时刷新 DNS。

完整检查步骤见 [排障：电脑打不开 tailnet 地址](troubleshooting.md#电脑打不开-tailnet-地址)。

## 五、手动配置（看不到 Tailscale 时）

适用场景：Windows 上运行 Tailscale，但 DSH 在 WSL 或容器里；或者当前环境没有可用的 `tailscale` 命令。插件不会调用 Tailscale，Serve 规则由你手动维护。

### 填写内容

| 字段 | 含义 | 示例默认值 |
| --- | --- | --- |
| 公网主机名 | tailnet 中运行 Tailscale 那台机器的主机名 | `desktop.tailxxxx.ts.net` |
| helper HTTPS 端口（映射后） | helper 映射到公网后的 `--https` 端口 | `443` |
| 当前实例 HTTPS 端口（映射后） | 当前 DSH 实例映射到公网后的 `--https` 端口 | `8443` |

两个 HTTPS 端口必须不同，并且不是 helper 本地端口和 DSH 本地端口。同一台机器有多个 DSH 实例时，每个实例填写自己的实例 HTTPS 端口；helper HTTPS 端口由整台机器共享。

页面还会显示：

- helper 本地端口：helper 实际监听的端口，Serve 目标要指向它；
- DSH 本地端口：当前实例实际监听的端口，插件自动识别；
- 两条可复制的 Serve 命令。

### 步骤

1. 在运行 Tailscale 的机器上确认 tailnet 主机名。
2. 在插件页面填好公网主机名和两个 HTTPS 端口，保存。
3. 记下页面显示的 helper 本地端口和 DSH 本地端口。
4. 在运行 Tailscale 的机器上执行两条命令：

```text
tailscale serve --bg --https=<helper HTTPS 端口> http://<target-address>:<helper 本地端口>
tailscale serve --bg --https=<实例 HTTPS 端口> http://<target-address>:<DSH 本地端口>
```

`<target-address>` 一般为 `127.0.0.1`。只有 Tailscale 在宿主机、DSH 在 WSL 或容器里时，才需要改成宿主机可达的地址，或者先做端口转发。

5. 回到插件页面点“重新检测”，确认二维码和永久入口出现。
6. 手机扫码配对并打开实例。

两条规则都要有。只配置实例端口时，实例能打开，但 App 无法通过 helper 配对和读取 token。

helper 本地端口变化后，要同步修改第一条规则。插件不会自动删除手动写的 Serve 规则；不再使用时请自行执行 `tailscale serve --https=<端口> off`。手动配置默认保存在 `~/.dsh-mobile-remote/config.json` 的 `settings.manual` 中。

## 六、手机 App 扫码连接

### 准备手机

1. 安装 Tailscale：<https://tailscale.com/download/android> 或手机应用商店；登录与电脑相同的账号，打开 VPN。
2. 从 [主仓库 Releases](https://github.com/TDC-TangChaoBanLi/dsh_mobile_web/releases) 下载最新 APK 并安装 DSH Mobile。如果系统提示不允许安装未知来源应用，按提示允许当前浏览器或文件管理器安装。
3. 如果手机 Tailscale 开启了“按应用代理”，确认 DSH Mobile 在允许列表里。

### 在 DSH 设置里找二维码

1. 电脑打开 DSH，进入 **Settings → DSH 移动端**。
2. 找到“本机”卡片或实例卡片里的“永久入口”二维码。两个二维码都能配对，推荐使用“本机”卡片的机器级二维码。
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

## 七、保证能收到通知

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
- **iPad 或 iPhone 能用吗**：目前只提供 Android App；手机浏览器可以通过永久入口访问 DSH，但没有 App 的配对、后台通知等功能。

## 开发与高级部署

源码克隆、本地插件安装、构建签名、容器高级网络、手动 Serve、插件配置参考等内容见 [开发与高级部署](development.md)。
