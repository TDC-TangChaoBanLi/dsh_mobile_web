# 文档索引

本目录说明 DSH Mobile 的当前设计、安装、访问凭证和排障方法。文档只描述当前状态，不记录修改历史。

| 文档 | 内容 |
| --- | --- |
| [install.md](install.md) | 普通用户安装：Windows/Linux/WSL、Tailscale 控制台、插件、二维码配对和通知 |
| [development.md](development.md) | 开发与高级部署：源码克隆、本地安装、构建签名、测试、容器和手动 Serve |
| [architecture.md](architecture.md) | 三端职责、端口与数据流、多实例、trusted-host、状态目录 |
| [access-and-token.md](access-and-token.md) | DSH token 生命周期、直达链接与永久链接、App 取 token、安全边界 |
| [troubleshooting.md](troubleshooting.md) | App 白屏、下拉菜单与视口、401/403、TLS、helper、Serve、通知 |
| [mobile-download-plan.md](mobile-download-plan.md) | App 内 blob 下载桥、存储位置与后续可见入口方案 |
| [ai-note.md](ai-note.md) | 面向 AI 编程助手的开发经验与常见坑 |
| [../IMPLEMENTATION.md](../IMPLEMENTATION.md) | 当前实现范围、验证状态与未验证项 |
| [../plugins/dsh-mobile-remote/docs/DETAIL.md](../plugins/dsh-mobile-remote/docs/DETAIL.md) | 插件功能、配置、安全与限制 |

## 先读哪一篇

- 普通用户第一次安装：读 [install.md](install.md)；或者直接看根目录 [README](../README.md)。
- 已经能用，想知道永久链接和 token 的关系：读 [access-and-token.md](access-and-token.md)。
- App 打开后白屏、401、403、证书错误或收不到通知：读 [troubleshooting.md](troubleshooting.md)。
- 从源码开发、构建、签名或使用容器/手动 Serve：读 [development.md](development.md)，再读 [architecture.md](architecture.md) 和 [ai-note.md](ai-note.md)。
