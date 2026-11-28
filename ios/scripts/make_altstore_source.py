#!/usr/bin/env python3
"""生成 AltStore / SideStore 可直接添加的 source JSON。

用法：
  python3 make_altstore_source.py \
      --version 1.0.0 --build 42 \
      --download-url https://github.com/OWNER/REPO/releases/download/ios-v1.0.0/SmoothBili-unsigned.ipa \
      --size 3145728 \
      --output smoothbili-source.json \
      --icon-url https://.../AppIcon.png \
      --repo-url https://github.com/OWNER/REPO \
      --date 2026-11-28T12:00:00Z

生成的 JSON 是 AltStore Source 格式，SideStore 也兼容。
把输出文件作为 Release 资产上传，或放到 GitHub Pages，
然后在 AltStore → Sources → + → Add Source 粘贴其 URL 即可。
"""

import argparse
import json


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--version", required=True)
    ap.add_argument("--build", required=True)
    ap.add_argument("--download-url", required=True)
    ap.add_argument("--size", required=True, type=int)
    ap.add_argument("--output", required=True)
    ap.add_argument("--repo-url", default="https://github.com/wcvjk8tnz8-create/smoothbili")
    ap.add_argument("--icon-url", default="")
    ap.add_argument("--date", default="")
    ap.add_argument("--bundle-id", default="com.smoothbili.ios")
    args = ap.parse_args()

    icon = args.icon_url or (
        f"{args.repo_url}/raw/main/ios/SmoothBili/Resources/Assets.xcassets/"
        "AppIcon.appiconset/AppIcon.png"
    )

    source = {
        "name": "SmoothBili · 哔哩滑滑",
        "identifier": "com.smoothbili.ios.source",
        "subtitle": "无广告、不追踪、非盈利的第三方 B 站客户端",
        "description": (
            "SmoothBili 是一个个人学习性质的第三方哔哩哔哩 iOS 客户端，"
            "与哔哩哔哩官方无任何关联。视频、封面、弹幕版权归哔哩哔哩及原作者所有。"
            "IPA 为未签名构建，AltStore / SideStore 会使用你自己的 Apple ID 签名后安装。"
        ),
        "website": args.repo_url,
        "iconURL": icon,
        "tintColor": "#FB7299",
        "featuredApps": ["com.smoothbili.ios"],
        "apps": [
            {
                "name": "哔哩滑滑",
                "bundleIdentifier": args.bundle_id,
                "developerName": "SmoothBili 开源项目",
                "subtitle": "无广告 · 不追踪 · 非盈利",
                "localizedDescription": (
                    "原生 SwiftUI 客户端：首页推荐、热门、排行榜、搜索、"
                    "DASH/MP4 播放、Canvas 弹幕、分P、评论、点赞投币收藏、"
                    "扫码登录、观看历史、收藏夹、UP 主主页、赞助页。"
                    "所有请求直连 B 站，不经过任何第三方服务器。"
                ),
                "iconURL": icon,
                "tintColor": "#FB7299",
                "category": "entertainment",
                "versions": [
                    {
                        "version": args.version,
                        "buildVersion": str(args.build),
                        "date": args.date,
                        "localizedDescription": "未签名构建，需由 AltStore / SideStore 签名后安装。",
                        "downloadURL": args.download_url,
                        "size": args.size,
                        "minOSVersion": "17.0",
                    }
                ],
            }
        ],
        "news": [],
    }

    with open(args.output, "w", encoding="utf-8") as f:
        json.dump(source, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"✓ 已生成 {args.output}")
    print(f"  version {args.version} ({args.build}), size {args.size} bytes")
    print(f"  downloadURL: {args.download_url}")


if __name__ == "__main__":
    main()
