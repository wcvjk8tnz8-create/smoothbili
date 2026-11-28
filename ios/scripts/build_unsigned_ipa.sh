#!/usr/bin/env bash
# 把 .app 打成标准 IPA（Payload/SmoothBili.app），不含任何签名。
#
# 用法：
#   ./build_unsigned_ipa.sh <path/to/App.app> <output.ipa>
#
# 标准 IPA 就是一个 zip，内含 Payload/ 目录。AltStore / SideStore /
# Sideloadly 会在安装时用用户自己的 Apple ID 重新签名。
set -euo pipefail

APP_DIR="${1:?用法: build_unsigned_ipa.sh <App.app> <out.ipa>}"
OUT="${2:?用法: build_unsigned_ipa.sh <App.app> <out.ipa>}"

if [ ! -d "$APP_DIR" ]; then
  echo "✗ 找不到 .app 目录: $APP_DIR" >&2
  exit 1
fi

APP_NAME="$(basename "$APP_DIR")"
INFO="$APP_DIR/Info.plist"
if [ ! -f "$INFO" ]; then
  echo "✗ 缺少 Info.plist: $INFO" >&2
  exit 1
fi

echo "==> 校验 Info.plist"
plutil -lint "$INFO"

BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INFO" 2>/dev/null || true)"
SHORT="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO" 2>/dev/null || true)"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$INFO" 2>/dev/null || true)"
echo "    Bundle ID : ${BUNDLE_ID:-（由构建设置展开）}"
echo "    版本      : ${SHORT:-?} (${BUILD:-?})"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/Payload"
cp -R "$APP_DIR" "$STAGE/Payload/$APP_NAME"

# 未签名产物不应残留签名目录；同时清掉垃圾文件
rm -rf "$STAGE/Payload/$APP_NAME/_CodeSignature"
find "$STAGE" -name '.DS_Store' -delete
find "$STAGE" -name '*.dSYM' -prune -exec rm -rf {} + 2>/dev/null || true

mkdir -p "$(dirname "$OUT")"
OUT_ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
rm -f "$OUT_ABS"

echo "==> 压缩为 IPA"
( cd "$STAGE" && zip -qry "$OUT_ABS" Payload )

echo "==> 自检"
unzip -t "$OUT_ABS" >/dev/null
if ! unzip -Z1 "$OUT_ABS" | grep -q "^Payload/$APP_NAME/Info.plist$"; then
  echo "✗ IPA 内缺少 Payload/$APP_NAME/Info.plist" >&2
  exit 1
fi

SIZE="$(stat -f%z "$OUT_ABS" 2>/dev/null || stat -c%s "$OUT_ABS")"
echo "    ✓ $OUT_ABS"
echo "      大小   : $((SIZE / 1024)) KB"
echo "      SHA256 : $(shasum -a 256 "$OUT_ABS" | cut -d' ' -f1)"
echo "      文件数 : $(unzip -Z1 "$OUT_ABS" | wc -l | tr -d ' ')"
