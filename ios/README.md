# SmoothBili for iOS · 哔哩滑滑

SwiftUI 原生 iPhone / iPad 客户端。**无广告、不追踪、非盈利**，与哔哩哔哩官方无任何关联。

所有请求由你的设备直连 B 站公开接口，**不经过任何第三方服务器、代理或 CDN**。

---

## 目录

- [为什么有这个版本](#为什么有这个版本)
- [功能清单](#功能清单)
- [拿到 IPA（三种方式）](#拿到-ipa三种方式)
- [安装到 iPhone / iPad](#安装到-iphone--ipad)
- [GitHub Actions 构建流程](#github-actions-构建流程)
- [本地构建（需要 Mac）](#本地构建需要-mac)
- [目录结构](#目录结构)
- [架构说明](#架构说明)
- [风控机制](#风控机制)
- [隐私与凭据](#隐私与凭据)
- [可选：导出已签名 IPA](#可选导出已签名-ipa)
- [已知限制](#已知限制)
- [常见问题](#常见问题)
- [免责声明](#免责声明)

---

## 为什么有这个版本

Web 版 SmoothBili 受浏览器规则限制，必须有一层服务端代理：

```
浏览器 ──CORS 限制──→ 你的服务器 ──→ B 站
```

代价是**所有用户共用一个服务器出口 IP**。B 站一旦把这个 IP 段标记（Cloudflare / Vercel 的境外段尤其容易被拦），首页就会报 `-352`，或视频流返回 403。再加一层 CDN 也解决不了 —— CDN 优化的是「用户 → 源站」，B 站看的是「源站 → B 站」的出口 IP。

原生 App 没有这些问题：

```
你的 iPhone ──URLSession──→ B 站
```

- 无 CORS、无 Referer 浏览器限制（原生可自由设置请求头）
- **出口 IP 就是你自己的蜂窝 / 宽带**，每个用户各自独立，无法被批量封禁
- `AVPlayer` 直接播 CDN，不受 Vercel 4.5 MB 响应体上限、60 s 超时、100 GB 带宽限制
- 不需要 Vercel、Cloudflare Worker、VPS、域名，**服务器成本为 0**

这也正是 PiliPlus 等原生客户端不撞风控的根本原因。本项目的接口形态与风控参数参考了 PiliPlus 与 bilibili-API-collect，但 UI、播放器、弹幕、缓存均为独立实现。

> 两个版本互不依赖：`src/` 是 Next.js Web 版，`ios/` 是原生版，共用同一套 WBI 签名规范。

---

## 功能清单

### 浏览
- 首页推荐（下拉刷新）、热门（分页加载更多）
- 「大家都在搜」热搜词，点击直达搜索
- 搜索：联想建议、五种排序（综合 / 播放 / 最新 / 弹幕 / 收藏）、五档时长筛选、分页
- 排行榜：全站 + 16 个分区，带排名、综合得分
- UP 主主页：头像、简介、粉丝数、投稿数，投稿按最新 / 最多播放排序
- 观看历史、收藏夹列表

### 播放
- `AVPlayer` 播放 B 站 MP4（`fnval=1` 的 durl 流），支持 Range 拖动
- 清晰度切换（360P ~ 4K，实际上限由账号决定）
- 0.75× / 1× / 1.25× / 1.5× / 2× 倍速
- 全屏播放、横屏、后台音频、`AVAudioSession` 正确配置
- **弹幕**：`CATextLayer` + `CADisplayLink` 自绘，滚动 / 顶部 / 底部三种模式，可调不透明度、字号、显示区域，seek 时自动重建弹幕池
- 分 P 选集切换，切换时同步重载弹幕
- 观看进度心跳上报（登录后）

### 互动
- 评论列表 + 楼中楼前三条预览
- 点赞 / 取消、投币、收藏到第一个收藏夹、一键三连
- 扫码登录（二维码本地生成）、粘贴 Cookie 兜底

### 其他
- 视频详情页：标题、播放/弹幕/点赞数、发布时间、UP 主入口、简介、相关推荐
- 设置：浅色/深色/跟随系统、默认清晰度、默认倍速、自动播放、弹幕四项参数、清除缓存
- 关于页、赞助页（AlipayHK 收款码）、应用图标与主题色
- 全局错误态 / 空态 / 加载态、下拉刷新、Toast 提示

---

## 拿到 IPA（三种方式）

**方式一：手动触发（最常用）**

```
GitHub 仓库 → Actions → 「iOS · 构建 IPA」→ Run workflow
```

可填版本号、是否创建 Release。约 5–10 分钟后在 Actions 产物或 Release 里下载 `SmoothBili-<版本>-unsigned.ipa`。

**方式二：打 tag 自动发 Release**

```bash
git tag ios-v0.0.1
git push origin ios-v0.0.1
```

`ios-v*` 的 tag 会自动构建、创建 Release、上传 IPA 与 `smoothbili-source.json`。

**方式三：本地构建**

见[本地构建](#本地构建需要-mac)。

> 推 `main` 且改动了 `ios/**` 时也会构建，但**不创建 Release**，产物在 Actions 的 Artifacts 里（保留 30 天）。

---

## 安装到 iPhone / iPad

IPA 是**未签名**的 —— GitHub Actions 上没有、也不需要你的 Apple 证书。安装时由下列工具用**你自己的 Apple ID** 现场签名：

| 工具 | 是否需要电脑 | 续签 |
|---|---|---|
| **AltStore** | 首次装 AltStore 需要，之后同 Wi-Fi 自动续签 | 自动 |
| **SideStore** | 首次配对需要 | 自动，可不连电脑 |
| **Sideloadly** | 每次签名需要 | 手动，7 天一次 |

以 Sideloadly 为例：

1. 下载 `SmoothBili-0.0.1-unsigned.ipa`
2. 电脑装 [Sideloadly](https://sideloadly.io)，USB 连接设备并解锁
3. 把 IPA 拖进窗口，填 Apple ID（建议用**备用 Apple ID**），点 Start
4. 设备上：**设置 → 通用 → VPN 与设备管理 → 信任你的 Apple ID**
5. iOS 16+ 还需：**设置 → 隐私与安全性 → 开发者模式 → 打开 → 重启**

**免费 Apple ID 的硬限制**（Apple 规定，不是本项目限制）：

- 签名 **7 天**有效，到期需续签
- 同时最多 **3 个**侧载 App
- 每周可注册的 App ID 数量有限
- 必须开启开发者模式

付费开发者账号（¥688/年）可取消 7 天与 3 个应用限制，也支持本项目[可选的签名导出](#可选导出已签名-ipa)。

**订阅更新**：把 Release 里的 `smoothbili-source.json` 链接粘进 AltStore / SideStore 的「添加源」，之后有新版本会直接出现在列表里。

> ⚠️ 只安装你自己构建或从本项目 Release 下载的 IPA。来路不明的修改版 IPA 可能窃取账号信息。

---

## GitHub Actions 构建流程

工作流：[`.github/workflows/ios.yml`](../.github/workflows/ios.yml)，运行在 `macos-15` runner（公开仓库免费）。

### 阶段一：快速校验（`verify`，约 1 分钟）

| 步骤 | 做什么 |
|---|---|
| WBI / MD5 算法自检 | 用 `swiftc` **独立编译** `MD5.swift` + `WBI.swift` + `AlgorithmTests.swift` 并运行 |
| 源码静态检查 | `static_check.py`：括号配对、双层 Optional 反模式、关键符号与资源清单 |
| 配置语法校验 | `plutil -lint` Info.plist、JSON / YAML 解析 |

算法自检的期望值由一份**独立的 Python 实现**（按 bilibili-API-collect 规范重写）算出，属于跨语言对拍，能抓出百分号编码、参数排序、`!'()*` 过滤、MD5 字节序等字节级错误。MD5 前两组是 RFC 1321 标准向量。

### 阶段二：构建（`build`，约 5–10 分钟）

```
brew install xcodegen
cd ios && xcodegen generate          # 由 project.yml 生成 .xcodeproj
写入版本号与构建号（git rev-list --count HEAD）
xcodebuild archive ... CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
build_unsigned_ipa.sh                # Payload/SmoothBili.app → zip → .ipa
upload-artifact
[可选] 导出签名 IPA
[可选] 创建 Release + 生成 AltStore 源
```

关键参数说明：

- `CODE_SIGNING_ALLOWED=NO` 让没有证书的 runner 也能归档出 `.app`
- 标准 IPA 就是一个含 `Payload/` 的 zip；AltStore 等工具会往里写 `_CodeSignature` 完成签名
- `CFBundleVersion` 用 commit 数，保证每次构建号递增
- runner 上不切换 Xcode 版本，直接用 `macos-15` 自带的 Xcode 16.x（iOS 17 SDK）

### 产物

| 文件 | 说明 |
|---|---|
| `SmoothBili-<v>-unsigned.ipa` | **主产物**，未签名，用于侧载 |
| `SmoothBili-<v>-signed.ipa` | 仅配置了签名 secrets 时生成 |
| `smoothbili-source.json` | AltStore / SideStore 源清单 |

---

## 本地构建（需要 Mac）

```bash
git clone https://github.com/wcvjk8tnz8-create/smoothbili.git
cd smoothbili/ios

brew install xcodegen
xcodegen generate
open SmoothBili.xcodeproj
```

在 Xcode 里选模拟器或真机直接 Run 即可。真机运行需要把 `Signing & Capabilities` 里的 Team 改成你自己的（免费 Apple ID 也行）。

命令行出未签名 IPA（与 CI 完全一致）：

```bash
xcodebuild archive \
  -project ios/SmoothBili.xcodeproj \
  -scheme SmoothBili \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$PWD/build/SmoothBili.xcarchive" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO -quiet

bash ios/scripts/build_unsigned_ipa.sh \
  build/SmoothBili.xcarchive/Products/Applications/SmoothBili.app \
  build/SmoothBili-unsigned.ipa
```

单独跑算法自检（不需要 Xcode 工程，只要装了 Swift 工具链）：

```bash
cd ios
swiftc -O -o /tmp/algtests \
  SmoothBili/Core/MD5.swift SmoothBili/Core/WBI.swift tests/AlgorithmTests.swift
/tmp/algtests

python3 scripts/static_check.py
```

---

## 目录结构

```
ios/
├── project.yml                       # XcodeGen 工程定义（唯一工程真相来源）
├── SmoothBili.xcodeproj/             # 生成物，已 gitignore
├── SmoothBili/
│   ├── Info.plist                    # 静态 plist（XcodeGen 也会按 project.yml 生成）
│   ├── App/
│   │   ├── SmoothBiliApp.swift       # @main、AVAudioSession、主题
│   │   └── RootView.swift            # 4 个 Tab
│   ├── Core/
│   │   ├── Endpoints.swift           # 接口常量 + CDN 白名单
│   │   ├── Models.swift              # 全部数据模型 + 容错类型
│   │   ├── MD5.swift                 # 纯 Swift MD5（不依赖 CommonCrypto）
│   │   ├── WBI.swift                 # WBI 签名
│   │   ├── DeviceIdentity.swift     # buvid / buvid 激活 / bili_ticket / dm_img
│   │   ├── BiliClient.swift         # URLSession 请求层：签名/缓存/重试/Cookie
│   │   ├── BiliService.swift        # 业务接口封装 + 弹幕 XML 解析
│   │   └── CredentialStore.swift    # Keychain 凭据
│   ├── Shared/
│   │   ├── Theme.swift              # 颜色与格式化
│   │   ├── RemoteImage.swift        # 带 Referer 的图片加载 + 双层缓存
│   │   └── VideoCard.swift          # 卡片 / 列表行 / 网格 / 状态视图
│   ├── Features/
│   │   ├── Home/ Search/ Ranking/ Space/ Profile/ Settings/ Sponsor/ Login/
│   │   ├── Video/VideoDetailView.swift
│   │   └── Player/
│   │       ├── BiliPlayerView.swift # AVPlayer + 控制条 + 全屏
│   │       └── DanmakuLayer.swift   # CATextLayer 弹幕引擎
│   └── Resources/Assets.xcassets/   # AppIcon / AccentColor / AlipayHK
├── tests/AlgorithmTests.swift        # 可独立 swiftc 编译的测试
└── scripts/
    ├── build_unsigned_ipa.sh
    ├── export_signed_ipa.sh
    ├── make_altstore_source.py
    └── static_check.py
```

---

## 架构说明

### 数据模型：全量容错

B 站同一字段在不同接口里类型经常不一致（`duration` 有时是秒数、有时是 `"12:34"`；`view` 有时是 Int、有时是 `"--"`）。`LooseInt` / `LooseString` 统一兜底，配合 `BiliResponse<T>` 对 `data: []` 的容错，**单个字段异常不会让整页解码失败**。

> 这些类型是 `Optional<LooseX>`，取值统一走 `.int` / `.string` / `.intValue` / `.stringValue` 扩展。写 `field?.value` 会得到双层 Optional（`T??`），编译不过 —— `static_check.py` 会把这种写法直接拦下。

### 请求层

`BiliClient`（actor）统一处理：

- WBI 签名（`nav` 取密钥，缓存 2 小时，`-352/-403` 丢密钥重试一次）
- 设备 Cookie 注入
- 内存缓存（推荐 60 s、热门 5 min、排行 10 min）
- 网络抖动重试、HTTP 412 风控提示
- 登录态凭据自动附加

### 播放器

`AVURLAsset` 带 `Referer` / `User-Agent` 请求头加载 B 站 CDN（B 站部分 CDN 校验来源）。播放地址走 `fnval=1` 拿 durl MP4 流，`AVPlayer` 原生可播，无需引入 dash.js 之类的第三方播放器。

### 弹幕

不用 SwiftUI 逐帧重绘（列表滚动时会掉帧），而是每条弹幕一个 `CATextLayer`，由 `CADisplayLink` 只更新 `position`。轨道按可用高度自动分配，滚动弹幕 8 秒走完，顶部/底部固定 4 秒后移除；检测到 seek 会清空重建，避免时间轴错乱。

### 图片

B 站图床校验 Referer，`RemoteImage` 自己发请求并带 `Referer: https://www.bilibili.com/`，`NSCache`（300 张 / 60 MB）+ 系统 `URLCache` 双层缓存。

---

## 风控机制

与 Web 版 `bilibase.ts` 对齐的四层，全部在设备本地完成：

| 机制 | 作用 | 实现 |
|---|---|---|
| **WBI 签名** | 缺了直接 `-352` | `WBI.swift`，密钥缓存 2 h |
| **buvid 激活** | 未激活的指纹不被承认 | `/x/frontend/finger/spi` 取 `b_3/b_4`，再 POST `ExClimbWuzhi` 激活一次 |
| **bili_ticket** | 官方说明「可降低风控概率」 | `HMAC-SHA256(key=XgwSnGZ1p, msg="ts"+ts)` 换 JWT，3 天缓存、并发去重 |
| **dm_img 参数** | 缺失时 `wbi/playurl` 直接返 412 | 未登录带四项 WebGL 环境常量，登录后改 `dm_img_switch=0` |

**原生版的一个天然优势**：设备指纹由同一台设备稳定持有。Web 版曾遇到「二维码生成在实例 A、轮询落在实例 B，buvid3 不一致导致登录不下发 Cookie」的问题，需要把指纹持久化到 Cookie；原生 App 里不存在多实例，指纹直接存 `UserDefaults` 即可。

---

## 隐私与凭据

- 登录凭据（SESSDATA / bili_jct / DedeUserID）存 **Keychain**，标记为 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` —— 不进 `UserDefaults`、不进 iCloud、不写文件
- 退出登录会显式删除 Keychain 项
- 没有统计、没有埋点、没有崩溃上报、没有第三方 SDK
- 全部网络请求只发往 `*.bilibili.com` / `*.hdslb.com` 等 B 站域名，见 `Endpoints.swift` 白名单
- 不请求通讯录、定位、相册、通知等任何权限
- **建议在侧载 App 里使用备用 Apple ID 登录 B 站**，虽然本项目是开源的，但任何第三方客户端都应以最小信任原则对待

---

## 可选：导出已签名 IPA

默认不需要。若你有付费开发者账号并想直接分发 ad-hoc 包，在仓库 Settings → Secrets and variables → Actions 添加：

| Secret | 内容 |
|---|---|
| `IOS_P12_BASE64` | 分发证书 `.p12` 的 base64：`base64 -i cert.p12 \| pbcopy` |
| `IOS_P12_PASSWORD` | `.p12` 密码 |
| `IOS_MOBILEPROVISION_BASE64` | `.mobileprovision` 的 base64 |
| `IOS_TEAM_ID` | Team ID（可留空，脚本从描述文件提取） |

CI 检测到这四个 secret 后，会额外跑 `export_signed_ipa.sh`：建立临时钥匙串、导入证书、安装描述文件、生成 `ExportOptions.plist`、`xcodebuild -exportArchive` 导出签名 IPA。该步骤设了 `continue-on-error`，**失败不会影响未签名主产物**。

---

## 已知限制

- **最低 iOS 17.0**（用了 `ContentUnavailableView`、新版 `searchable` 等 API）
- 播放优先 MP4（durl）流；DASH 仅作回退，暂不支持 HLS 直播与杜比视界
- 直播、番剧、动态、稍后再看暂未实现（Web 版也没有）
- 清晰度上限由 B 站账号决定：未登录约 480P，登录约 1080P，大会员才能 1080P+ / 4K
- 收藏固定投到第一个收藏夹，暂未提供收藏夹选择器
- 免费签名 7 天有效，需续签（AltStore 可自动）
- 未上架 App Store，也不计划上架

---

## 常见问题

**Q：Actions 里 `xcodegen generate` 报 "No such file"？**
确认 workflow 里是 `cd ios && xcodegen generate`。`project.yml` 里的 `sources` 路径是相对 `ios/` 的，不能从仓库根目录执行。

**Q：Archive 报签名相关错误（exit 65）？**
检查 `xcodebuild archive` 是否带了 `CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGNING_IDENTITY=""`。runner 上没有任何证书，漏一个就会失败。

**Q：IPA 装不上 / 打开闪退？**
优先查三件事：证书是否已信任、开发者模式是否开启、签名是否过期。免费签名 7 天，过期表现就是点开直接闪退。

**Q：首页空白 / 报 `风控校验失败`？**
原生 App 直连，一般不会撞 IP 封禁。若出现，通常是网络环境本身的问题（比如运营商劫持、公司网络代理），或 WBI 密钥临时失效 —— 下拉刷新即可重新取密钥。登录账号也能显著降低风控概率。

**Q：视频加载失败？**
播放地址有时效，返回重进即可。若持续失败，检查是否登录（未登录部分视频不给高码率流），以及网络能否访问 B 站 CDN。

**Q：能不能不签名直接装？**
不能。iOS 要求所有 App 必须签名，区别只是用谁的证书。本项目产出未签名 IPA，由 AltStore / Sideloadly 用你的免费 Apple ID 签名。

**Q：`swiftc` 算法自检在本地怎么跑？**
见[本地构建](#本地构建需要-mac)最后一段，不需要 Xcode 工程，只要装了 Swift 工具链。

---

## 免责声明

本项目是个人学习性质的开源作品，**与哔哩哔哩（bilibili）官方无任何关联**，未获其授权或认可。站内视频、封面、弹幕、头像等内容的版权归哔哩哔哩及原作者所有，本项目仅通过公开接口读取并展示，不存储、不二次分发任何内容。

项目永久免费、无广告、非盈利；赞助不解锁任何功能。使用第三方客户端登录账号存在一定风险，请自行评估，建议使用备用账号。作者不对账号异常、数据丢失或任何间接损失负责。

代码许可：**AGPL-3.0**，见仓库根目录 [`LICENSE`](../LICENSE)。
