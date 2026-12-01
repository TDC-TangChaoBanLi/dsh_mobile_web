# 实施说明

本文件记录 PLAN.md 的落地决策与验证状态。项目已拆成三个仓库：

| 仓库 | 工作区路径 |
| --- | --- |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_web.git> | 当前目录（总仓库） |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin.git> | `plugins/dsh-mobile-remote/`（submodule） |
| <https://github.com/TDC-TangChaoBanLi/dsh_mobile_app.git> | `android/`（submodule） |

## 关键决策

1. **直连 Serve，不做反向代理。** Tailscale Serve 保留原始 Host；DSH 的 Host/Origin 信任墙通过 profile 的 `connection.trustedHosts` 解决。插件页面可调用 `configEditor` 一键写入，也可手动加一次 `--trusted-host`；写入后每次启动无需再加。这样 helper 保持 PLAN 要求的“只读 + 重定向”，不变成完整隧道。
2. **端口隔离而非路径前缀。** 每个实例独立 HTTPS 端口；DSH cookie 的 authority 是 `host:port`，端口隔离天然避免多实例 cookie 混淆。helper 使用独立端口。
3. **token 重写。** 插件通过 `ctx.connection.authenticatedUrl()` 取得当前进程 token，把 origin 改写为 tailnet 的 `https://host:httpsPort`；DSH 的 token 不绑定 authority，重启后由插件心跳更新。
4. **helper 独立。** 插件 detached spawn；事件由插件写 `events.jsonl`，helper 只读并广播；无远程写端点。
5. **状态全局但按 HOME 隔离。** 默认 `~/.dsh-mobile-remote`；容器 DSH 的 HOME 不同，因此不会被宿主插件读到或影响。
6. **App 专用签名。** 已生成 `android/keystore/dshmobile-release.keystore`（别名 `dshmobile`，CN=DSH Mobile），keystore/密码被 gitignore，不再复用 BanLiMusic 的 key。
7. **三仓库拆分。** 总仓库只保留文档、集成脚本和 submodule 指针；插件与 App 各自独立提交/推送。总仓库通过 `.gitmodules` 使用 HTTPS URL。

## 数据结构

- `config.json`：机器 id、secret、名称、默认实例、端口、helper 设置。
- `instances/<id>.json`：每 DSH 进程的心跳、端口、token URL、会话指标。
- `serve.json`：本插件拥有的 Serve 映射。
- `events.jsonl`：`session.completed` / `session.anomaly` / `instance.online|offline` / `helper.started`。
- helper API v1：`/healthz`、`/v1/status`、`/v1/events`、`/v1/stream`、`/v1/instances/:id/token`、`/p/<secret>/[i/:id]`。
- App 加密状态：machines / settings / cursors / instancePrefs / notifiedIds。

## 已实现

- [x] 环境探测（平台/WSL/容器/Tailscale JSON）
- [x] 端口分配、Serve 对账、外部规则保护、撤销
- [x] 实例登记、token URL 重写、心跳
- [x] helper 进程、SSE、事件重放、永久链接 302
- [x] 会话事件采集（turn/end → completed/anomaly）
- [x] Settings 页面：环境/接入/实例/helper/自启/凭证/清理
- [x] QR（vendored MIT 编码器）
- [x] Linux systemd 自启、失败分类、降级
- [x] Android 加密存储、配对、仪表盘、WebView、设置
- [x] 前台 SSE + WorkManager 兜底通知
- [x] 插件单测与 App JVM 单测
- [x] release 签名脚本与校验

## 验证状态

| 项 | 状态 |
| --- | --- |
| 插件 `node --test` | 通过（33 项） |
| 插件隔离 DSH 启动 | 通过（3901；客户端模块出现在 boot manifest；API 200） |
| 宿主 web profile 安装 | 已安装；并为 `sim-03.tail8df64c.ts.net` 写入 `connection.trustedHosts`，之后启动无需 `--trusted-host` |
| 真实 Tailscale 探测 | 通过：Running、`sim-03.tail8df64c.ts.net`、1.104.7；自动分配 helper 443 / 实例 8443 |
| 真实 Serve 写入 | 通过：helper 443、实例 8443，Tailscale Serve 规则已生效 |
| 自动 trusted-host 写入 | 通过：插件启动时自动写 ConfigEditor；可信 Host API 401、evil Host 403 |
| 宿主 DSH 3080 / 容器 3890 | GUI 未重启；容器 PID 与端口保持不变；当前宿主页面已含客户端模块 |
| App `./kotlin test` / `build` | 通过（18 项 JVM 单测） |
| release APK 签名 | 通过（CN=DSH Mobile，包名 com.dshmobile.app，0.1.1，专用 keystore） |
| 真实 Serve 映射 | 通过：`https://sim-03.tail8df64c.ts.net/` helper 200、`/v1/status` 401、`:8443` DSH token 页 200 |
| 真机 WebView/相机/通知 | 未验证（本机无设备/模拟器） |
| 容器 DSH 无影响 | 通过隔离路径与独立 HOME 保证；验证时只读检查 |

## 交付产物

- 插件：`plugins/dsh-mobile-remote/`（submodule；本地 link 安装进 `web` profile）。
- 签名 APK：`dist/DSHMobile-0.1.1-release.apk` + `.sha256`，证书 CN=DSH Mobile，SHA-256 `f68d2f63…`；keystore 在 `android/keystore/`（别名 `dshmobile`，gitignore）。
- 脚本：`tools/sign-android.sh`、`tools/verify-plugin.sh`、`tools/test-profile.sh`。
- 宿主 helper 当前在 `127.0.0.1:39765` 运行；Tailscale Serve 已把 443 → helper、8443 → DSH。
- 三个 GitHub 仓库均已 push `main`；全新 clone + `--recurse-submodules` 验证通过。

## 未完成/后续

- 新机器仍需要一次性 `sudo tailscale set --operator=$USER`；本机已完成。
- 子模块内提交后需在对应子仓库 push，再在总仓库提交新的 submodule 指针。
- Windows/macOS 自启只提供手动说明，未实现一键命令。
- 无真机时无法验证相机权限、WebView cookie、通知点击与国产 ROM 后台行为。
