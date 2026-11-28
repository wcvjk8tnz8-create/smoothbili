#!/usr/bin/env python3
"""本仓库版本迭代（本地用，无需令牌）。

  python3 scripts/bump.py small    # 0.0.1 → 0.0.1.1
  python3 scripts/bump.py major    # 0.0.1.2 → 0.0.2
  python3 scripts/bump.py huge     # 0.0.2 → 0.1.0
  python3 scripts/bump.py status

VERSION 是唯一真源；其余文件由本脚本同步派生。
"""
import datetime
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]


def parse(v):
    p = [int(x) for x in v.strip().split(".")]
    while len(p) < 3:
        p.append(0)
    return p


def fmt(p):
    return ".".join(str(x) for x in p)


def bump(v, level):
    p = parse(v)
    major, minor, patch = p[0], p[1], p[2]
    small = p[3] if len(p) > 3 else 0
    if level == "small":
        return fmt([major, minor, patch, small + 1])
    if level == "major":
        return fmt([major, minor, patch + 1])
    if level == "huge":
        return fmt([major, minor + 1, 0])
    raise SystemExit("level: small / major / huge / status")


def platform(v):
    p = parse(v)
    small = p[3] if len(p) > 3 else 0
    return f"{fmt(p[:3])}+{small + 1}"


def replace(path, pattern, repl, count=1):
    p = ROOT / path
    if not p.is_file():
        return False
    t = p.read_text(encoding="utf-8")
    out, n = re.subn(pattern, repl, t, count=count, flags=re.M)
    if n:
        p.write_text(out, encoding="utf-8")
        print(f"  ✓ {path}")
    return bool(n)


def main():
    level = sys.argv[1] if len(sys.argv) > 1 else "status"
    vf = ROOT / "VERSION"
    cur = vf.read_text(encoding="utf-8").strip() if vf.is_file() else "0.0.1"
    if level == "status":
        print("当前版本:", cur, "→ 平台:", platform(cur))
        print("下次 tag: ios-v%s / android-v%s" % (cur, cur))
        return
    new = bump(cur, level)
    p = parse(new)
    small = p[3] if len(p) > 3 else 0
    plat = platform(new)
    three = fmt(p[:3])
    print(f"{cur} → {new}  (平台 {plat})")

    vf.write_text(new + "\n", encoding="utf-8")
    print("  ✓ VERSION")

    meta = {
        "version": new,
        "major": p[0], "minor": p[1], "patch": p[2], "small": small,
        "platform": plat,
        "iosTag": "ios-v" + new,
        "androidTag": "android-v" + new,
        "updated": datetime.date.today().isoformat(),
    }
    (ROOT / "version.json").write_text(
        json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("  ✓ version.json")

    # Flutter 应用
    replace("pubspec.yaml", r"^version:\s*.*$", "version: " + plat)
    # npm / Next.js
    replace("package.json", r'("version"\s*:\s*")[^"]+(")',
            lambda m: m.group(1) + plat + m.group(2))
    # 旧 Swift iOS 客户端（仅 Web 仓库有）
    replace("ios/SmoothBili/Info.plist",
            r"(<key>CFBundleShortVersionString</key>\s*<string>)[^<]*(</string>)",
            lambda m: m.group(1) + three + m.group(2))
    replace("ios/SmoothBili/Info.plist",
            r"(<key>CFBundleVersion</key>\s*<string>)[^<]*(</string>)",
            lambda m: m.group(1) + str(small + 1) + m.group(2))
    replace("ios/project.yml",
            r'(CFBundleShortVersionString:\s*")[^"]*(")',
            lambda m: m.group(1) + three + m.group(2))
    # PiliPlay 仓库的原生 SwiftUI iOS 前端
    replace("ios-swiftui/PiliPlay/Info.plist",
            r"(<key>CFBundleShortVersionString</key>\s*<string>)[^<]*(</string>)",
            lambda m: m.group(1) + three + m.group(2))
    replace("ios-swiftui/PiliPlay/Info.plist",
            r"(<key>CFBundleVersion</key>\s*<string>)[^<]*(</string>)",
            lambda m: m.group(1) + str(small + 1) + m.group(2))
    replace("ios-swiftui/project.yml",
            r'(CFBundleShortVersionString:\s*")[^"]*(")',
            lambda m: m.group(1) + three + m.group(2))

    print("\n下次 CI tag: ios-v%s / android-v%s" % (new, new))
    print("提交建议: git add -A && git commit -m 'chore(version): %s'" % new)


if __name__ == "__main__":
    main()
