# 实现与验证状态

本文件记录当前实现范围、验证结果和未验证项。设计、安装、token 与排障说明见 [docs/README.md](docs/README.md)。

## 仓库

| 仓库 | 工作区路径 |
| --- | --- |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_web.git> | 当前目录（总仓库） |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin.git> | `plugins/dsh-mobile-remote/`（submodule） |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_app.git> | `android/`（submodule） |

## 实现范围

- 环境探测：平台、WSL、容器、Tailscale 安装与登录状态、tailnet 域名。
- 端口分配与 Serve 对账：helper 和每个实例独立 HTTPS 端口；不覆盖外部规则；不使用 `tailscale serve reset`。
- 实例登记：实例标识、心跳、token URL 重写、会话指标。
- helper：独立进程、健康监控、状态、token、事件流、永久链接 302。
- 会话事件：完成、异常、实例上下线、helper 启动。
- Settings 页面：环境、接入、实例、helper、自启、凭证、清理、二维码。
- trusted-host：通过 `configEditor` 自动写入 profile；支持关闭和手动降级。
- Linux systemd 用户单元自启；其他平台给出手动说明。
- Android App：加密存储、扫码配对、仪表盘、WebView 访问、设置、通知。
- WebView 兼容性：打开前检查系统 WebView 版本；页面空白时展示版本、地址和控制台错误；始终提供“在浏览器中打开”兜底。
- 打开实例前通过 helper 的 token 接口拉取最新 token；收到 401 自动重试；修复重定向后重复加载的竞争。
- WebView 视口高度修正：部分 Android 16 + WebView 158 会把 `100%`/`100vh` 计算成 0；App 在页面可见和加载完成时注入 `window.innerHeight` 像素高度，并监听尺寸变化。
- 系统返回键：左右侧边栏 → 聊天界面；聊天界面 → 退到后台并回到桌面，保留 WebView；DSH 页面内的弹窗先用 Escape 关闭。
- 实例页顶栏压缩为 48dp，浏览器入口改为图标。
- 首屏体验：显式使用 WebView HTTP 缓存（DSH 资源仍按 ETag 重新校验）；加载期间显示深色加载层，并等待 DSH 启动页消失后才显示 WebView，避免露出浅色启动页。
- Windows Desktop 支持：插件支持 `tailscaleBin` 配置和 `DSH_MOBILE_TAILSCALE_BIN` 环境变量；helper 启动时设置 `ELECTRON_RUN_AS_NODE=1`，适配 Electron。
- 前台 SSE 与 WorkManager 后台轮询。
- 插件单元测试、App JVM 单元测试、release 签名脚本。

## 数据结构

- `config.json`：机器 id、配对密钥、名称、默认实例、端口、helper 设置。
- `instances/<id>.json`：每个 DSH 进程的心跳、端口、token URL、会话指标。
- `serve.json`：本插件拥有的 Serve 映射。
- `events.jsonl`：`session.completed`、`session.anomaly`、`instance.online|offline`、`helper.started`。
- helper API v1：`/healthz`、`/v1/status`、`/v1/events`、`/v1/stream`、`/v1/instances/:id/token`、`/p/<secret>/[i/:id]`。
- App 加密状态：machines、settings、cursors、instancePrefs、notifiedIds；token 不持久化。

## 验证状态

| 项 | 状态 |
| --- | --- |
| 插件 `node --test` | 本次通过（36 项） |
| 插件隔离 DSH 启动 | 既有记录，本次未复验（临时 `DSH_HOME`，端口 3901；客户端模块出现在 boot manifest；API 200） |
| 从 GitHub 安装 | 本次通过（临时 profile，不带提交号，安装默认分支；bundle 出现在 `--dump-config`） |
| 真实 Tailscale 探测 | 既有记录，本次未复验（Running、tailnet 域名可读；helper 443 / 实例 8443） |
| 真实 Serve 写入 | 既有记录，本次未复验（helper 443、实例 8443，规则已生效） |
| 自动 trusted-host 写入 | 既有记录，本次未复验（可信 Host 返回 401、非法 Host 返回 403） |
| 宿主 DSH 与容器 DSH 隔离 | 既有记录，本次未复验（只读检查；容器 PID 与端口未变化） |
| App `./kotlin test` | 本次通过（24 项 JVM 单测） |
| App `./kotlin build` | 本次通过 |
| App release 构建与签名 | 本次通过（0.1.7 / versionCode 8；CN=DSH Mobile，包名 `com.dshmobile.app`，专用 keystore） |
| 真机 WebView 打开实例 | 本次通过（Honor Android 16 真机，WebView 158；0.1.7 页面正常渲染） |
| 真机相机 / 通知 / 后台行为 | 未验证 |
| 真机系统返回键 | 本次通过（左右侧边栏返回聊天，聊天界面退到后台并保留页面） |
| 真机紧凑顶栏与浏览器图标 | 本次通过（48dp 顶栏，浏览器入口为图标） |
| Windows DSH Desktop | 未验证（本机没有 Windows Desktop 运行环境） |

## 交付产物

- 插件：`plugins/dsh-mobile-remote/`（submodule；可本地 link 安装，也可从 GitHub 固定提交安装）。
- 签名 APK：`dist/DSHMobile-0.1.7-release.apk` 和 `.sha256`；keystore 在 `android/keystore/`（别名 `dshmobile`，已被 gitignore）。
- 脚本：`tools/sign-android.sh`、`tools/verify-plugin.sh`、`tools/test-profile.sh`。
- 文档：根目录 `README.md`、`docs/`、本文件，以及插件子仓库的 `docs/DETAIL.md`。

## 未完成与限制

- 新机器仍需要一次性 `sudo tailscale set --operator=$USER`。
- 子模块内提交后需在对应子仓库 push，再在总仓库提交新的子模块指针。
- Windows/macOS 自启只提供手动说明，未实现一键命令。
- 相机权限、通知点击、国产 ROM 后台行为尚未在真机上验证；WebView 打开实例已在 Honor Android 16 真机（WebView 158）上验证。
- Windows DSH Desktop 的插件安装、`tailscaleBin` 探测和 Electron helper 启动未在真实 Desktop 环境中验证；需要按文档在 Windows 上确认。
- 永久链接依赖 helper 端口、配对密钥和 tailnet 域名；任一变化都需要重新扫码。
- 插件卸载不会自动清理 Serve 规则和 helper；需要先在页面点“清理”。
