# 开发与高级部署

本页面向开发者和需要高级部署的用户。普通用户安装请读 [安装与配置](install.md)。

## 仓库结构

| 仓库 | 作用 | 工作区路径 |
| --- | --- | --- |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_web.git> | 总仓库：文档、脚本、子模块 | 当前目录 |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin.git> | DSH 插件与 helper | `plugins/dsh-mobile-remote/` |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_app.git> | Android App | `android/` |

普通用户不需要克隆仓库，直接从 DSH 插件界面或 `dsh plugin` 安装插件即可。下面的内容用于本地开发、构建和高级部署。

## 开发入口

- Android App 构建与结构：[android/README.md](../android/README.md)
- 开发经验和常见坑：[ai-note.md](ai-note.md)
- 架构与数据流：[architecture.md](architecture.md)
- 插件原理、单端口路径、内置网关、Windows/Linux/容器/WSL 教程和安全：[插件 DETAIL](https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin/blob/main/docs/DETAIL.md)
- 当前实现范围与验证状态：[IMPLEMENTATION.md](../IMPLEMENTATION.md)

## 系统权限与高级部署

普通用户只需要按 [安装文档](install.md) 完成基础安装；本节保留各系统的权限细节、手动 Serve、WSL 和容器等高级用法。

| 系统 | 一次性准备 | 之后运行 Serve 的身份 |
| --- | --- | --- |
| Linux | `sudo tailscale set --operator=$USER` | 当前用户 |
| Windows | 不需要 `--operator`；先按普通用户运行，权限不足时用管理员 PowerShell | 普通用户（失败时管理员） |
| macOS（开源版） | 无 `--operator`；直接 `sudo tailscale serve` | root |
| macOS（App Store 版） | 直接运行 | 当前用户 |

### Linux

执行一次：

```bash
sudo tailscale set --operator=$USER
```

没有这一步时，插件可以探测状态，但写入 Serve 规则会被 Tailscale 拒绝。授权后，当前用户可以直接运行 `tailscale serve`，插件也能正常调用。

### Windows

Windows 不需要 `tailscale set --operator`，这个命令是 Linux 上用于开放本地 socket 权限的。

**先按普通用户运行。** Windows 上 `tailscale serve` 能否由普通用户写入取决于安装方式。Tailscale 1.104.7 的普通 PowerShell 可以执行 `tailscale serve --bg` 和 `serve off`；插件页面报 `tailscale-permission` 时再改用管理员方式。

#### DSH Desktop

1. 从开始菜单或托盘正常启动 DSH Desktop，不要默认以管理员身份运行整个 Desktop。
2. 在 **Plugins → Add plugin** 中安装插件，不要用 `--profile web`。
3. 打开 **Settings → DSH 移动端**，让插件尝试写 Serve 规则。
4. 如果提示权限不足：
   - 关闭 DSH Desktop；
   - 以管理员身份打开 PowerShell，手动执行下面的 Serve 命令；
   - 再以普通用户启动 DSH Desktop，插件会检测并复用目标匹配的规则。

手动 Serve 命令只需要一条，目标是内置网关。端口用插件“接入方式”里显示的 Tailscale 端口：

```powershell
& "C:\Program Files\Tailscale\tailscale.exe" serve --bg --https=443 http://127.0.0.1:39770
```

如果使用 Funnel，把 `serve` 换成 `funnel --bg --yes`，端口只能是 443、8443 或 10000。插件只删除自己记录的规则，不会覆盖外部规则。

#### DSH Web

可以在普通 PowerShell 中启动 `dsh web`。如果写 Serve 规则时报 `access denied`，改用管理员 PowerShell 启动，或者按上面的方式手动添加规则。

#### Tailscale 路径

插件会按以下顺序查找 `tailscale.exe`：

1. 插件配置 `tailscaleBin`；
2. 环境变量 `DSH_MOBILE_TAILSCALE_BIN`；
3. `PATH`；
4. `C:\Program Files\Tailscale\tailscale.exe` 和 `C:\Program Files (x86)\Tailscale\tailscale.exe`。

Tailscale 装在其它目录（例如 `D:\Softwares\Tailscale\tailscale.exe`）时，插件会报告 `tailscale-missing`。任选一种方式：

- 设置用户环境变量，然后**完全退出并重新启动 DSH Desktop**：

```powershell
[Environment]::SetEnvironmentVariable(
  'DSH_MOBILE_TAILSCALE_BIN',
  'D:\Softwares\Tailscale\tailscale.exe',
  'User'
)
```

- 在 **Settings → DSH 移动端 → 环境** 卡片的“Tailscale 路径”输入框中填写完整路径并保存。这个值保存在插件状态里，不需要改 profile。

也可以在插件行配置：

```yaml
- id: dsh-mobile-remote
  name: dsh-mobile-remote
  config:
    tailscaleBin: 'D:\Softwares\Tailscale\tailscale.exe'
```

优先级为：插件页面的路径 > 插件行 `tailscaleBin` > `DSH_MOBILE_TAILSCALE_BIN` > `PATH` > 标准安装目录。插件页面的环境卡片会显示实际使用的路径和错误原因。

#### Desktop 的网关与 helper

DSH Desktop 运行在 Electron 下。插件拉起网关（内含 helper）时会设置 `ELECTRON_RUN_AS_NODE=1`，让 Desktop 的可执行文件以 Node 方式运行网关。普通 `dsh web` 会忽略这个变量，行为不变。

DSH Desktop 下，插件启动的网关与当前 DSH 进程绑定：插件退出时会停止自己启动的网关，网关也会在父进程消失或私有 IPC 通道关闭时自行退出。这样桌面自动更新可以替换程序文件并正常重启；重新打开 Desktop 后网关会自动启动。普通 `dsh web` 下网关仍独立存活。

如果网关卡片显示启动失败，先看 `gateway.log` 和页面上的错误；Electron 的 fuses 被裁剪得较严格时，可能需要在同一环境里用 Node 手动启动网关，或改用 `dsh web` 运行 DSH。

### WSL

插件在 **DSH 所在的环境**里执行 `tailscale` 命令，不会自动跨到 Windows 调用 `tailscale.exe`。因此分两种情况。

#### 方案 A：在 WSL 内安装 Tailscale（推荐）

这是功能完整的方式：插件能自动探测 tailnet、写 Serve、生成永久入口和二维码。

在 **WSL 终端**执行：

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
sudo tailscale set --operator=$USER
tailscale status
```

确认 `tailscale status` 显示 `Running` 后，重启 WSL 里的 `dsh web`。插件会把 WSL 这个节点发布到 tailnet；手机访问的是 WSL 节点的主机名，而不是 Windows 节点的主机名。

同一台 Windows 机器上可以同时存在 Windows 和 WSL 两个 tailnet 节点，这是正常的。只要手机能访问 WSL 节点即可。

#### 方案 B：WSL 里没有 Tailscale

插件和内置网关仍然在 WSL 里运行，Tailscale 只在 Windows。插件在 WSL 里看不到 Windows 的 Tailscale，因此不会自动写规则；但不需要为 helper 和 DSH 各写一条，只需要在 Windows 上写一条指向 WSL 网关的规则。

先在 Windows PowerShell 验证 Windows 能访问 WSL 的 `u_gateway_local`：

```powershell
curl.exe -i http://127.0.0.1:39770/__dsh_gateway/healthz
```

返回 401 才说明通了；不通时先启用 WSL 镜像网络或做本机转发，不要直接写 WSL 网卡地址，因为网关只监听 WSL 的 `127.0.0.1`。

```powershell
$ts = 'C:\Program Files\Tailscale\tailscale.exe'
& $ts serve --bg --https=443 http://127.0.0.1:39770
```

使用 Funnel 时把 `serve` 换成 `funnel --bg --yes`，端口只能是 443、8443 或 10000。插件里的接入方式填 Windows 节点的公网地址；不需要把网关放到 Windows。

#### 另一种方式：容器内单独运行 Tailscale

也可以在 Ubuntu 容器里安装并登录 Tailscale，让容器成为 tailnet 里的另一个节点。
功能上可行，但手机访问的是容器节点的主机名，不是宿主机的主机名；需要给容器
`/dev/net/tun` 和相应权限，或在容器里使用 userspace 网络。只想复用宿主机 Tailscale
时，不建议这样做。

### macOS

开源版 Tailscale 的 `tailscale serve` 需要 `sudo`；App Store 版通常直接运行即可。插件页面会显示实际失败原因。


## 源码仓库与克隆

```bash
git clone --recurse-submodules https://github.com/TDC-TangChaoBanLi/dsh_mobile_web.git
cd dsh_mobile_web

# 已经克隆但未初始化子模块时
git submodule update --init --recursive
```

三个仓库的分工：

| 仓库 | 工作区路径 | 内容 |
| --- | --- | --- |
| `dsh_mobile_web` | 当前目录 | 文档、集成脚本、子模块指针 |
| `dsh_mobile_plugin` | `plugins/dsh-mobile-remote/` | DSH 插件、helper、设置页面 |
| `dsh_mobile_app` | `android/` | Android App |

## 本地安装插件

### DSH Desktop

打开 DSH Desktop 的 **Plugins → Add plugin**，选择 `plugins/dsh-mobile-remote` 目录，或粘贴：

```text
github:TDC-TangChaoBanLi/dsh_mobile_plugin
```

Desktop 使用自己的 profile，不要用 `--profile web` 安装。安装后重启 Desktop。

### 方式一：从本地目录安装

已经按上一节克隆仓库后，在仓库根目录执行：

```bash
dsh plugin --profile web add "$PWD/plugins/dsh-mobile-remote"
```

这会把子模块目录以链接方式加入 `web` profile。之后在子模块里修改代码，重启 DSH 即可生效，不需要重新安装。

### 方式二：从 GitHub 仓库安装（不需要克隆）

DSH 的插件管理器支持 pnpm 的 Git 地址，可以直接从 GitHub 安装。使用插件仓库，不要使用总仓库：

```bash
dsh plugin --profile web add \
  "github:TDC-TangChaoBanLi/dsh_mobile_plugin"
```

等价的 HTTPS 写法：

```bash
dsh plugin --profile web add \
  "git+https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin.git"
```

也可以把同样的安装 spec 粘贴到 DSH 的 **Plugins → Add plugin** 对话框。插件管理器会在安装前用 `git ls-remote` 检查 GitHub 是否可达，然后交给 pnpm 下载。

注意事项：

- **必须使用 `dsh_mobile_plugin` 的地址。** 总仓库 `dsh_mobile_web` 的根目录没有 `package.json`，不能作为插件包安装。
- 不写提交号时安装仓库默认分支的最新代码；需要可复现的版本时，可以自行在地址后追加提交号。
- 当前插件没有构建步骤，安装后直接可用。如果以后加入 `prepare` 脚本，pnpm 10 及以上会拒绝在未授权时执行构建脚本；DSH 会列出待授权的包，需要在该 profile 的 `pnpm-workspace.yaml` 中写入 `allowBuilds`，或在插件页面点“允许这些脚本并重试”。授权等同于允许该包的代码在安装时以当前用户权限执行，只对可信来源授权。
- 仓库是私有仓库时，需要提前配置 Git 凭据或 SSH。DSH 的 GitHub 预检查会关闭 Git 的交互式密码提示；预检查失败会直接报告 `spec-host`，不会卡在等待输入。
- 包里的 `"private": true` 只阻止发布到 npm，不影响从 Git 安装。

### 安装后检查

```bash
dsh --profile web --dump-config | grep -A 3 dsh-mobile-remote
```

重启 DSH，打开 **Settings → DSH 移动端**。页面会显示环境、接入、实例、helper、自启和凭证等卡片。

### 卸载

先在插件页面点“清理”，撤销本插件拥有的 Serve 规则并停止 helper，再执行：

```bash
dsh plugin --profile web remove dsh-mobile-remote
```

只删除包不会自动清理 Serve 规则和 helper 进程。

## 插件配置参考

插件行的配置字段：

| 字段 | 默认值 | 作用 |
| --- | --- | --- |
| `enabled` | `true` | 设为 `false` 时插件不启动，也不注册页面和路由 |
| `autoTrustHost` | `true` | 启动时自动把主入口 Host 写入 `connection.trustedHosts` |
| `stateDirectory` | `~/.dsh-mobile-remote` | 状态目录；优先级低于环境变量 `DSH_MOBILE_STATE_DIR` |
| `tailscaleBin` | 自动探测 | `tailscale.exe` 的完整路径；用于 Desktop 或非标准安装目录 |

状态文件 `config.json` 中的常用设置：

| 字段 | 默认值 | 作用 |
| --- | --- | --- |
| `settings.autoStartHelper` | `true` | DSH 启动时自动拉起 helper，并在 helper 失联时重启 |
| `settings.heartbeatMs` | `10000` | 实例心跳间隔，单位毫秒，最小 2000；决定 token URL 刷新速度 |
| `settings.gateway` | 见下表 |内置网关监听地址、网关进程、Basic Auth 用户名和哈希 |
| `settings.routes` | Tailscale Serve 启用 | 接入方式列表；Tailscale 方式可改 `httpsPort`，外部方式填写 `publicOrigin` |
| `settings.instancePaths` | 自动分配 | 实例的 `/dsh/vN` 路径 |

`settings.gateway` 常用字段：

| 字段 | 默认值 | 作用 |
| --- | --- | --- |
| `enabled` | `true` | 是否启用网关；关闭后所有入口不可用 |
| `listen` | `127.0.0.1:39770` | 内置网关监听地址，只允许回环 |
| `auth.user` | `dsh` | Basic Auth 用户名 |
| `auth.salt` / `auth.hash` | 空 | scrypt 盐和哈希；只保存哈希，不保存明文 |

常用环境变量：

| 变量 | 作用 |
| --- | --- |
| `DSH_MOBILE_STATE_DIR` | 覆盖状态目录，便于测试或多套实例隔离 |
| `DSH_MOBILE_TAILSCALE_BIN` | 指定 `tailscale` 可执行文件路径 |
| `DSH_MOBILE_HELPER_PORT` | helper 命令行直接启动时使用的回环端口 |
| `DSH_MOBILE_OUTPUT_DIR` | 签名脚本输出目录，默认仓库根目录的 `dist/` |
| `DSH_MOBILE_KEYSTORE` | 签名脚本使用的 keystore 路径 |
| `DSH_MOBILE_KEYSTORE_PASS_FILE` | keystore 密码文件路径 |
| `DSH_MOBILE_KEY_ALIAS` | keystore 别名，默认 `dshmobile` |

## trusted-host 深入

插件首次启动时通过 DSH 的 `configEditor` 写入，写入后的 profile 片段等价于：

```yaml
- id: connection
  name: "@deepseek-ai/dsh-client-connection"
  inject: [webStartup]
  config:
    trustedHosts:
      - <tailnet-host>
```

不带端口的条目匹配该主机的任意端口，因此 Serve 端口变化时不需要改配置。

如果自动写入失败，插件页面会显示原因和手动命令。也可以直接在启动 DSH 时加一次参数：

```bash
dsh --profile web --trusted-host <tailnet-host>
```

`--trusted-host` 只对本次启动有效；长期使用应写入 profile 配置。设置 `autoTrustHost: false` 可以完全关闭自动写入，由你自行管理。

## 网关与 Tailscale 深入

DSH Web 默认使用 3080；端口被占用时 DSH 会启动失败，不会自动顺延。需要换端口时使用 `--port 0` 或指定一个空闲端口。插件读取 DSH 实际绑定的端口，并写进 gateway.json 的 `/dsh/vN` 路由。

插件生成 gateway.json 后，Tailscale 只保留一条指向网关的规则：

```text
tailscale serve --bg --https=443 http://127.0.0.1:39770
# 或
tailscale funnel --bg --yes --https=443 http://127.0.0.1:39770
```

查看当前规则：

```bash
tailscale serve status
tailscale funnel status
```

插件不会使用 `tailscale serve reset`。它只撤销自己记录过、且目标仍然匹配的规则；其他工具写入的规则会保留。内置网关未运行或认证未配置时，插件会移除自己写入的 Tailscale 网关规则，避免留下无认证的入口。

## 构建 Android App

```bash
cd android
./kotlin test
./kotlin build
./kotlin build -v release
```

环境：

- JDK 25。
- Android SDK Platform 37.0，Build-Tools 37.0.0。
- 在 `android/local.properties` 写入 SDK 路径，或设置 `ANDROID_HOME`：

```properties
sdk.dir=~/project/android-sdk
```

`release` 产物是未签名的。签名前需要 `android/keystore/` 中的 keystore 和密码文件（不随仓库提交，请另行备份）：

```bash
# 仓库根目录，产物写入根 dist/
tools/sign-android.sh

# 或在 App 子模块内，产物写入 android/dist/
cd android && tools/sign-android.sh
```

也可以用环境变量覆盖：

```bash
export DSH_MOBILE_KEYSTORE="~/project/keystore/dshmobile-release.keystore"
export DSH_MOBILE_KEYSTORE_PASS_FILE="~/project/keystore/keystore.pass"
export DSH_MOBILE_KEY_ALIAS=dshmobile
tools/sign-android.sh
```

产物为 `dist/DSHMobile-<version>-release.apk` 和对应的 `.sha256`。App 版本唯一来源是 `android/androidApp/module.yaml` 的 `versionName` 和 `versionCode`。

## 测试与验证

```bash
# 插件单元测试
tools/verify-plugin.sh

# 隔离 DSH：临时 DSH_HOME、端口 3901，不触碰当前开发环境的 GUI 和容器 DSH
tools/test-profile.sh

# App 单元测试与构建
cd android && ./kotlin test && ./kotlin build
```

`tools/test-profile.sh` 使用隔离 DSH_HOME 启动插件；没有内置网关 或 Tailscale 时会跳过 trusted-host 检查，不写入任何网关规则。
