# 版本规则

> `smoothbili` Web 仓库已废弃归档，本规则只适用于 `PiliPlay`。

**版本机制当前只作用于 `PiliPlay` 客户端仓库**。
`smoothbili` Web 仓库已于 2026-11-28 废弃归档，不再参与版本迭代。
`VERSION` 文件是唯一真源，其余文件由 `scripts/bump.py` 派生。

## 规则

| 级别 | 触发词 | 例子 | 变化 |
|---|---|---|---|
| 基线 | — | `0.0.1` | 全部归零 |
| **小改动** | `small` / 小改 | `0.0.1.1` → `0.0.1.2` | 第四段 +1 |
| **大改动** | `major` / 大改 | `0.0.1.2` → `0.0.2` | 第三段 +1，第四段清零 |
| **超大改动** | `huge` / 超大改 | `0.0.2` → `0.1.0` | 第二段 +1，后两段清零 |

## 平台映射

Flutter / npm / iOS 只接受三段语义化版本，所以第四段映射到 build number：

| VERSION | pubspec / package.json | CFBundleShortVersionString |
|---|---|---|
| `0.0.1` | `0.0.1+1` | `0.0.1` |
| `0.0.1.1` | `0.0.1+2` | `0.0.1` |
| `0.0.1.2` | `0.0.1+3` | `0.0.1` |
| `0.0.2` | `0.0.2+1` | `0.0.2` |
| `0.1.0` | `0.1.0+1` | `0.1.0` |

`+1` 的偏移是为了让每个 VERSION 都对应唯一的平台字符串（build 0 在
Android 上不合法）。CI 里 `lib/scripts/build.ps1` 会把 build number 覆写成
`git rev-list --count HEAD`，本地 `version.json` 里的 `platform` 只是占位。

## 怎么用

```bash
python3 scripts/bump.py status     # 看当前版本
python3 scripts/bump.py small      # 小改动
python3 scripts/bump.py major      # 大改动
python3 scripts/bump.py huge       # 超大改动
git add -A && git commit -m 'chore(version): 0.0.1.1' && git push
```

或者直接跟我说「小改 / 大改 / 超大改」，我会对两个仓库同步 bump、
推提交并触发双平台构建。

## CI tag 约定

- iOS：`ios-v<VERSION>`（如 `ios-v0.0.1.1`；workflow 也会从 pubspec 自动派生）
- Android：`android-v<VERSION>`（dispatch 时手动填 `tag` 输入框）
- Web：`package.json` 一改，Vercel 自动重新部署

## 记录

每次 bump 会同步更新：`VERSION`、`version.json`、`pubspec.yaml`（Flutter）、
`package.json`（Web）、`ios/SmoothBili/Info.plist` 与 `ios/project.yml`（旧 Swift 客户端）。
