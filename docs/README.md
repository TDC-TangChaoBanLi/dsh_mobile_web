# 文档索引

本目录说明 DSH Mobile 的当前设计、安装、访问凭证和排障方法。文档只描述当前状态，不记录修改历史。

| 文档 | 内容 |
| --- | --- |
| [install.md](install.md) | 用户安装：单端口原理、Windows 桌面版、Linux、Linux 容器、WSL、内置网关、手机扫码和通知 |
| [development.md](development.md) | 开发与高级部署：源码克隆、本地安装、构建签名、测试、容器高级网络、WSL 和手动 Serve |
| [architecture.md](architecture.md) | 组件与单端口路径、数据流、多实例、trusted-host、状态目录 |
| [access-and-token.md](access-and-token.md) | DSH token 生命周期、直达链接与永久链接、App 取 token、安全边界 |
| [public-access.md](public-access.md) | 单端口 `/dsh/vN` 路径、内置网关、Basic Auth、Tailscale/Cloudflare/TryCloudflare/frp 接入 |
| [public-exposure-security.md](public-exposure-security.md) | 公网暴露风险、隐藏安全配置、密码锁定、限流熔断、安全告警和永久入口更换 |
| [ports-and-urls.md](ports-and-urls.md) | 端口和地址的固定名称、默认值、配置项对应关系与修改影响 |
| [troubleshooting.md](troubleshooting.md) | App 白屏、下拉菜单与视口、401/403/429/421/503、TLS、helper、Serve、通知与安全告警 |
| [mobile-download-plan.md](mobile-download-plan.md) | App 内 blob 下载桥、存储位置与后续可见入口方案 |
| [ai-note.md](ai-note.md) | 面向 AI 编程助手的开发经验与常见坑 |
| [../IMPLEMENTATION.md](../IMPLEMENTATION.md) | 当前实现范围、验证状态与未验证项 |
| [插件 DETAIL](https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin/blob/main/docs/DETAIL.md) | 插件原理、单端口路径、内置网关、Windows/Linux/容器/WSL 教程、手机连接、安全与限制 |

## 先读哪一篇

- 普通用户第一次安装：读 [install.md](install.md)；或者直接看根目录 [README](../README.md)。
- 只想快速了解单端口原理：读根目录 [README](../README.md) 的“原理”一节，或 [插件说明](https://github.com/TDC-TangChaoBanLi/dsh_mobile_plugin/blob/main/docs/DETAIL.md#原理)。
- 使用 Windows 桌面版、Linux、容器或 WSL：读 [install.md](install.md) 对应章节。
- 已经能用，想知道永久链接和 token 的关系：读 [access-and-token.md](access-and-token.md)。
- 想从公网访问，或使用 Funnel/Cloudflare/frp：读 [public-access.md](public-access.md)，再读 [公网暴露安全说明](public-exposure-security.md)。
- 想确认某个端口或 URL 指什么、默认值是多少：读 [ports-and-urls.md](ports-and-urls.md)。
- App 打开后白屏、401、403、证书错误或收不到通知：读 [troubleshooting.md](troubleshooting.md)。
- 从源码开发、构建、签名或使用容器高级网络：读 [development.md](development.md)，再读 [architecture.md](architecture.md) 和 [ai-note.md](ai-note.md)。
