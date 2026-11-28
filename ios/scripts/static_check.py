#!/usr/bin/env python3
"""iOS 源码静态检查（不依赖 Xcode / Swift 工具链）。

CI 里真正的编译由 xcodebuild 完成；这个脚本负责抓那些
"编译能过但语义不对" 或 "明显手误" 的问题，跑得很快：
  1. 所有 .swift 的括号 / 字符串 / 注释配对
  2. 双层 Optional 反模式（LooseInt? / LooseString? 用 ?.value 会拿到 T??）
  3. 关键类型与入口的存在性
  4. 资源清单与 plist / yaml / json 语法

用法：python3 ios/scripts/static_check.py
"""

import json
import plistlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]          # 仓库根
IOS = ROOT / "ios"
SWIFT_DIR = IOS / "SmoothBili"

errors: list[str] = []
warnings: list[str] = []


def check_braces(text: str, path: Path) -> None:
    """简单状态机：跳过字符串字面量与注释后检查 () [] {} 配对。"""
    stack: list[tuple[str, int]] = []
    pairs = {")": "(", "]": "[", "}": "{"}
    i, n = 0, len(text)
    line = 1
    state = "code"   # code | str | line_comment | block_comment
    while i < n:
        c = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if c == "\n":
            line += 1
            if state == "line_comment":
                state = "code"
            i += 1
            continue
        if state == "line_comment":
            i += 1
            continue
        if state == "block_comment":
            if c == "*" and nxt == "/":
                state = "code"
                i += 2
                continue
            i += 1
            continue
        if state == "str":
            if c == "\\":
                i += 2
                continue
            if c == '"':
                state = "code"
            i += 1
            continue
        # code
        if c == "/" and nxt == "/":
            state = "line_comment"
            i += 2
            continue
        if c == "/" and nxt == "*":
            state = "block_comment"
            i += 2
            continue
        if c == '"':
            state = "str"
            i += 1
            continue
        if c in "([{":
            stack.append((c, line))
        elif c in ")]}":
            if not stack or stack[-1][0] != pairs[c]:
                errors.append(f"{path.relative_to(ROOT)}:{line} 括号不匹配，遇到 '{c}'")
                return
            stack.pop()
        i += 1
    if state in ("str", "block_comment"):
        errors.append(f"{path.relative_to(ROOT)} 文件结束时仍处于 {state} 状态")
    if stack:
        c, line = stack[-1]
        errors.append(f"{path.relative_to(ROOT)}:{line} 未闭合的 '{c}'")


def main() -> None:
    swift_files = sorted(SWIFT_DIR.rglob("*.swift"))
    if not swift_files:
        errors.append("未找到任何 .swift 文件")
    print(f"Swift 文件: {len(swift_files)} 个")

    all_text = ""
    for f in swift_files:
        text = f.read_text(encoding="utf-8")
        all_text += "\n" + text
        check_braces(text, f)

    # 双层 Optional 反模式（忽略注释里作为反面示例出现的文字）
    # + request(...) 必须带 path: 标签（BiliClient.request 第一个参数有外部标签）
    for f in swift_files:
        for idx, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
            code = line.split("//", 1)[0]
            if "?.value" in code:
                errors.append(
                    f"{f.relative_to(ROOT)}:{idx} 使用了 '?.value' —— "
                    "LooseInt? / LooseString? 是双层 Optional，"
                    "请用 .int / .string / .intValue / .stringValue"
                )
            m = re.search(r"(?<!func )\brequest\((.{0,24})", code)
            if m:
                tail = m.group(1).strip()
                # 跨行调用（request( 后直接换行）由下一行带 path:，跳过
                if tail and not tail.startswith(")") and "path:" not in tail:
                    errors.append(
                        f"{f.relative_to(ROOT)}:{idx} 调用 request(...) 缺少 'path:' 标签"
                    )

    # 关键符号存在性
    required = [
        ("@main", "App 入口"),
        ("struct SmoothBiliApp", "App 结构体"),
        ("struct RootView", "Tab 根视图"),
        ("actor BiliClient", "网络层"),
        ("enum WBI", "WBI 签名"),
        ("enum MD5", "MD5"),
        ("actor DeviceIdentity", "设备指纹"),
        ("final class CredentialStore", "Keychain 凭据"),
        ("struct VideoDetailView", "视频详情页"),
        ("struct BiliPlayerView", "播放器"),
        ("struct DanmakuLayer", "弹幕层"),
        ("struct LoginView", "登录页"),
        ("struct SponsorView", "赞助页"),
        ("AVPlayer", "AVFoundation 播放"),
        ("HMAC<SHA256>", "bili_ticket HMAC"),
        ("kSecClassGenericPassword", "Keychain"),
    ]
    for token, desc in required:
        if token not in all_text:
            errors.append(f"缺少关键符号 {token}（{desc}）")

    if all_text.count("@main") != 1:
        errors.append(f"@main 应恰好出现 1 次，实际 {all_text.count('@main')} 次")

    # 资源清单
    assets = SWIFT_DIR / "Resources" / "Assets.xcassets"
    for name in [
        "Contents.json",
        "AppIcon.appiconset/Contents.json",
        "AppIcon.appiconset/AppIcon.png",
        "AccentColor.colorset/Contents.json",
        "AlipayHK.imageset/Contents.json",
        "AlipayHK.imageset/AlipayHK.png",
    ]:
        if not (assets / name).exists():
            errors.append(f"缺少资源文件 ios/SmoothBili/Resources/Assets.xcassets/{name}")

    for j in assets.rglob("Contents.json"):
        try:
            json.loads(j.read_text(encoding="utf-8"))
        except Exception as e:
            errors.append(f"资源清单 JSON 非法: {j.relative_to(ROOT)}: {e}")

    # Info.plist
    pl = SWIFT_DIR / "Info.plist"
    if not pl.exists():
        errors.append("缺少 ios/SmoothBili/Info.plist")
    else:
        try:
            with pl.open("rb") as f:
                d = plistlib.load(f)
            for k in ["CFBundleIdentifier", "CFBundleShortVersionString",
                      "CFBundleVersion", "UIBackgroundModes"]:
                if k not in d:
                    errors.append(f"Info.plist 缺少 {k}")
        except Exception as e:
            errors.append(f"Info.plist 解析失败: {e}")

    # project.yml（不强制 pyyaml，用基础检查）
    yml = IOS / "project.yml"
    if not yml.exists():
        errors.append("缺少 ios/project.yml")
    else:
        y = yml.read_text(encoding="utf-8")
        for token in ["name: SmoothBili", "type: application", "platform: iOS",
                      "sources:", "schemes:", "SmoothBili:"]:
            if token not in y:
                errors.append(f"project.yml 缺少 '{token}'")
        try:
            import yaml
            parsed = yaml.safe_load(y)
            if parsed.get("name") != "SmoothBili":
                errors.append("project.yml 解析后 name 不是 SmoothBili")
        except ImportError:
            warnings.append("未安装 pyyaml，project.yml 仅做文本检查")
        except Exception as e:
            errors.append(f"project.yml YAML 非法: {e}")

    # 行数统计
    total_lines = sum(len(f.read_text(encoding="utf-8").splitlines()) for f in swift_files)
    print(f"Swift 总行数: {total_lines}")

    print()
    for w in warnings:
        print(f"  ⚠ {w}")
    if errors:
        print(f"✗ 静态检查失败，共 {len(errors)} 项：")
        for e in errors:
            print(f"  • {e}")
        sys.exit(1)
    print("✓ 静态检查全部通过")
    sys.exit(0)


if __name__ == "__main__":
    main()
