# DSH Mobile

在 Tailscale tailnet 内发布本机 DSH 实例，供手机浏览器与 Android App 使用。项目拆成三个 Git 仓库，当前仓库是总仓库，另外两个以 Git submodule 引入：

| 仓库 | 地址 | 工作区路径 | 内容 |
| --- | --- | --- | --- |
| 总仓库 | <https://github.com/TDC-TangChaoBanLi/dsh_mobile_web.git> | 当前目录 | 文档、集成脚本、submodule 指针 |
| 插件仓库 | <https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin.git> | `plugins/dsh-mobile-remote/` | DSH bundle：Host 插件、helper、Settings 页面 |
| App 仓库 | <https://github.com/TDC-TangChaoBanLi/dsh_mobile_app.git> | `android/` | Android App：Kotlin Toolchain + Compose |

设计需求见 [PLAN.md](PLAN.md)，落地说明见 [IMPLEMENTATION.md](IMPLEMENTATION.md)。

## 克隆

```bash
git clone --recurse-submodules https://github.com/TDC-TangChaoBanLi/dsh_mobile_web.git
cd dsh_mobile_web
# 已克隆但未初始化子模块时：
git submodule update --init --recursive
```

子模块更新：

```bash
git submodule update --remote --merge
```

## 快速开始

### 1. 插件

```bash
# 在仓库根目录准备 pnpm（不修改全局）
npm install --prefix .tools pnpm@10
export PATH="$PWD/.tools/node_modules/.bin:$PATH"
dsh plugin --profile web add "$PWD/plugins/dsh-mobile-remote"
```

重启 DSH 后打开 **Settings → DSH 移动端**。插件启动时会通过 DSH 的
`configEditor` 自动把 tailnet 域名写入当前 profile 的
`connection.trustedHosts`，因此之后**每次启动都不需要**再加
`--trusted-host`；页面也保留“自动写入 trusted-host”按钮和手动命令作为降级。
可在插件行配置 `autoTrustHost: false` 关闭自动写入。

Tailscale Serve 需要一次性操作员权限：

```bash
sudo tailscale set --operator=$USER
```

之后插件会读取 DSH 的实际监听端口（`ctx.webServer.port`），自动分配 HTTPS 端口并执行：

```text
tailscale serve --bg --https=<port> http://127.0.0.1:<dshPort>
```

详见[插件文档](plugins/dsh-mobile-remote/docs/DETAIL.md)。

### 2. Android App

```bash
cd android
./kotlin test
./kotlin build
./kotlin build -v release
```

签名（keystore 在 App 子模块的 `android/keystore/`，已被 gitignore）：

```bash
# 仓库根目录，签名产物写入根 dist/
tools/sign-android.sh

# 或直接在 App 子模块内，产物写入 android/dist/
cd android && tools/sign-android.sh
```

也可用环境变量覆盖：

```bash
export DSH_MOBILE_KEYSTORE="<KEYSTORE_DIR>/dshmobile-release.keystore"
export DSH_MOBILE_KEYSTORE_PASS_FILE="<KEYSTORE_DIR>/keystore.pass"
export DSH_MOBILE_KEY_ALIAS=dshmobile
tools/sign-android.sh
```

产物：`dist/DSHMobile-<version>-release.apk`。

新克隆请从备份恢复 `android/keystore/`（不随仓库提交），并按需创建 `android/local.properties`。

## 签名说明

本项目使用 App 仓库内的专用 release keystore（别名 `dshmobile`，CN=DSH Mobile），
位于 `android/keystore/`，被 `.gitignore` 忽略；请另行备份，丢失后无法覆盖升级
已安装的 App。脚本不打印密码，也不把秘密写入仓库。App 包名为
`com.dshmobile.app`，当前版本 `0.1.1`。

## 运行前提

- 宿主机与手机登录同一 Tailscale 账号，启用 MagicDNS 与 HTTPS 证书。
- 已执行一次 `sudo tailscale set --operator=$USER`，否则 Serve 规则写入会被拒绝。
- DSH 版本在 bundle 的 `engines.dsh` 范围内（当前 `0.2.2-rc.5`）。
- Android 8.0（API 26）及以上。
- 首次接入可让插件自动写入 `connection.trustedHosts`；之后启动无需 `--trusted-host`。

## 验证

```bash
tools/verify-plugin.sh          # 插件单测（转调子模块 scripts/verify.sh）
tools/test-profile.sh           # 隔离 DSH（端口 3901，临时 DSH_HOME）
cd android && ./kotlin test && ./kotlin build
```

`tools/test-profile.sh` 不触碰当前 3080 GUI 或容器内的 3890 DSH。

## 安全边界

- 仅 tailnet 可达，不使用 Funnel、不暴露公网。
- 每台机器独立配对密钥，可在插件页面轮换；App 端用 Android Keystore 加密保存。
- helper 只读 + 重定向，无远程启动或控制接口。
- 不修改 DSH 核心、不收集遥测、不上传数据。

## 已知限制

- 本机 Tailscale Serve 已生效（443 → helper、8443 → DSH）；新机器仍需一次性 `sudo tailscale set --operator=$USER`。
- 本机没有 Android 设备/模拟器：真机 WebView、相机、通知行为需在设备上验证。
- 自启一键启用目前只实现 Linux systemd 用户单元；Windows/macOS 需手动配置。
- 多实例依赖每个实例安装并加载本插件；未安装插件的实例只能被检测到，不能生成 token 链接。
- 容器内 DSH 与宿主机 `HOME` 不同，插件按 `HOME` 过滤，不会操作容器实例。
- 子模块是独立仓库；在子模块内的提交需要进入对应目录 push，不能只提交总仓库的指针。
