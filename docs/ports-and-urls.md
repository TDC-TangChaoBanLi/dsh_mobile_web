# 端口与地址名称

本文给出一套固定名称，插件配置、命令示例和文档都使用这套名称，避免同一个端口在不同位置出现不同叫法。名称中的 `p_` 表示端口，`u_` 表示地址，`path_` 表示路径。

## 名称表

| 名称 | 含义 | 默认值或公式 | 示例 |
| --- | --- | --- | --- |
| `p_dsh` | DSH Web 实际监听的回环端口 | `3080` | `127.0.0.1:3080` |
| `p_helper_http` | helper 监听的回环 HTTP 端口 | `39765` | `127.0.0.1:39765` |
| `p_gateway` | 内置网关监听的回环端口 | `39770` | `127.0.0.1:39770` |
| `p_ts_serve` | Tailscale Serve 的公网 HTTPS 端口 | `443` | `443` |
| `p_ts_funnel` | Tailscale Funnel 的公网 HTTPS 端口 | `8443` | `8443` |
| `p_public` | 任意外部入口的公网 HTTPS 端口 | 由隧道决定 | `443`、`8443`、`39761` |
| `path_helper` | helper 的公开基础路径 | 固定为 `/dsh/p` | `/dsh/p` |
| `path_instance` | DSH 实例的公开路径 | `/dsh/v1`、`/dsh/v2` 等 | `/dsh/v1` |
| `u_dsh_local` | DSH 本地地址 | `http://127.0.0.1:p_dsh` | `http://127.0.0.1:3080` |
| `u_helper_local` | helper 本地地址 | `http://127.0.0.1:p_helper_http` | `http://127.0.0.1:39765` |
| `u_gateway_local` | 内置网关本地地址，也是外部隧道的本地目标 | `http://127.0.0.1:p_gateway` | `http://127.0.0.1:39770` |
| `u_gateway_health` | 网关认证探针 | `http://127.0.0.1:p_gateway/__dsh_gateway/healthz` | `http://127.0.0.1:39770/__dsh_gateway/healthz` |
| `u_public` | 公网入口地址 | `https://<入口主机>[:p_public]` | `https://host.ts.net` |
| `u_helper_public` | helper 公网基础地址 | `u_public` + `path_helper` | `https://host.ts.net:8443/dsh/p` |
| `u_instance_public` | 实例公网地址 | `u_public` + `/dsh/vN` | `https://host.ts.net:8443/dsh/v1` |

表中的 `39761` 只是外部入口端口的示例，不是默认值；它可以是 Tailscale Serve 或 Cloudflare/frp 实际使用的任意公开端口。

`p_dsh` 不是插件固定的值，插件会读取 DSH 实际监听端口。`p_helper_http` 被占用时，helper 会改用操作系统分配的空闲端口，并把实际端口写回配置。`p_gateway` 只允许绑定回环地址。

## 默认配置示例

`config.json` 中与端口和路径相关的默认值：

```json
{
  "ports": {
    "helperHttp": 39765
  },
  "settings": {
    "gateway": {
      "listen": "127.0.0.1:39770"
    },
    "routes": [
      {
        "id": "tailscale-serve",
        "kind": "tailscale",
        "httpsPort": 443,
        "enabled": true
      },
      {
        "id": "tailscale-funnel",
        "kind": "tailscale",
        "httpsPort": 8443,
        "enabled": false
      }
    ],
    "instancePaths": {
      "<实例标识>": "v1"
    }
  }
}
```

对应关系：

| 配置项或页面位置 | 使用的名称 | 默认值 |
| --- | --- | --- |
| `ports.helperHttp` | `p_helper_http` | `39765` |
| 页面“内置网关 → 监听地址”；`settings.gateway.listen` | `u_gateway_local`、`p_gateway` | `127.0.0.1:39770` |
| 页面“接入方式 → HTTPS 端口”（Tailscale Serve）；`settings.routes[].httpsPort` | `p_ts_serve` | `443` |
| 页面“接入方式 → HTTPS 端口”（Tailscale Funnel）；`settings.routes[].httpsPort` | `p_ts_funnel` | `8443` |
| 页面“接入方式 → 公网地址”；`settings.routes[].publicOrigin` | `u_public` | 由用户填写 |
| `settings.instancePaths` | `path_instance` | 自动分配 `v1`、`v2` |
| helper 基础路径 | `path_helper` | 固定为 `/dsh/p` |

## 改端口时的影响

| 改动 | 需要同步修改 |
| --- | --- |
| `p_dsh` | 插件读取实际端口，一般不需要手动改；网关目标会在下一次对账时更新 |
| `p_helper_http` | helper 自动选择空闲端口并写回；网关目标由插件更新 |
| `p_gateway` | Tailscale 由插件自动改写目标；Cloudflare、frp、TryCloudflare 和手动 Serve 要改成新的 `u_gateway_local` |
| `p_ts_serve` 或 `p_ts_funnel` | 在插件“接入方式”里修改端口；插件会删除旧端口的规则并写入新端口，公网地址变化后需要重新扫码 |
| `p_public` | 修改插件的“公网地址”，并同步修改外部隧道 |
| `path_helper` | 固定为 `/dsh/p`，不提供配置项 |
