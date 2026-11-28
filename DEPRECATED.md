# SmoothBili 已废弃

**废弃日期**：2026-11-28
**继任项目**：[PiliPlay](https://github.com/wcvjk8tnz8-create/PiliPlay)

## 为什么

Web 版受结构限制，B 站请求必须由服务端代理，出口 IP 容易被风控；
Vercel 还有 4.5 MB 响应体上限，无法转发视频流。原生客户端的请求从
用户自己的设备发出，没有共用出口 IP 的问题，体验也更完整。

PiliPlay 从 PiliNara / PiliPlus（GPL-3.0）定制而来，现按平台拆成两套前端：

| 平台 | 前端 | 位置 |
|---|---|---|
| iOS | **原生 SwiftUI** | `PiliPlay/ios-swiftui/` |
| Android | Flutter | `PiliPlay/lib/` + `android.yml` |

## 本仓库还留着什么

- `src/`：Next.js Web 客户端（含 WBI 签名、服务端代理、赞助页）
- `ios/`：更早期的 Swift（非 SwiftUI）客户端留存
- 文档里关于 B 站风控、Vercel/Cloudflare 部署的排查记录，仍有参考价值

## 我该做什么

- 想继续用客户端 → 去 [PiliPlay Releases](https://github.com/wcvjk8tnz8-create/PiliPlay/releases)
- 已部署的 Web 站点 → 归档不影响运行；要下线请自行删除 Vercel / Cloudflare 项目
- 曾把 `SESSION_SECRET` 配在 Vercel → 归档不会清除环境变量，建议一并删除

## 状态

仓库已设为 **Archived（只读）**。Issues / PR / 推送均被禁用。
需要恢复时，仓库 Settings → 取消勾选 Archive this repository 即可。

许可与署名仍按原 `LICENSE` / `NOTICE` 保留，不因归档失效。
