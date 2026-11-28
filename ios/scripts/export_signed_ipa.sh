#!/usr/bin/env bash
# 【可选】用自有证书把 .xcarchive 导出为已签名 IPA。
#
# 绝大多数用户不需要这一步 —— 未签名 IPA 配合 AltStore / SideStore 即可，
# 且不需要每年 $99 的 Apple Developer 账号。
# 只有当你想直接分发 ad-hoc 包时才配置下列环境变量：
#
#   IOS_P12_BASE64              证书 .p12 的 base64
#   IOS_P12_PASSWORD            .p12 密码
#   IOS_MOBILEPROVISION_BASE64 .mobileprovision 的 base64
#   IOS_TEAM_ID                 Team ID（可从描述文件自动提取，留空亦可）
#
# 用法：./export_signed_ipa.sh <SmoothBili.xcarchive> <out.ipa>

set -euo pipefail

ARCHIVE="${1:?用法: export_signed_ipa.sh <xcarchive> <out.ipa>}"
OUT="${2:?用法: export_signed_ipa.sh <xcarchive> <out.ipa>}"

: "${IOS_P12_BASE64:?缺少 IOS_P12_BASE64}"
: "${IOS_P12_PASSWORD:?缺少 IOS_P12_PASSWORD}"
: "${IOS_MOBILEPROVISION_BASE64:?缺少 IOS_MOBILEPROVISION_BASE64}"

[ -d "$ARCHIVE" ] || { echo "✗ 找不到 xcarchive: $ARCHIVE" >&2; exit 1; }

WORK="$(mktemp -d)"
KC_PASS="smoothbili-ci-$$"
KC="$WORK/build.keychain-db"
BUNDLE_ID="com.smoothbili.ios"

cleanup() {
  security delete-keychain "$KC" 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

echo "==> 解码签名材料"
echo "$IOS_P12_BASE64" | base64 -D -o "$WORK/cert.p12"
echo "$IOS_MOBILEPROVISION_BASE64" | base64 -D -o "$WORK/profile.mobileprovision"

security cms -D -i "$WORK/profile.mobileprovision" > "$WORK/profile.plist" 2>/dev/null
PROFILE_UUID="$(/usr/libexec/PlistBuddy -c 'Print :UUID' "$WORK/profile.plist")"
PROFILE_NAME="$(/usr/libexec/PlistBuddy -c 'Print :Name' "$WORK/profile.plist")"
TEAM="${IOS_TEAM_ID:-$(/usr/libexec/PlistBuddy -c 'Print :TeamIdentifier:0' "$WORK/profile.plist" 2>/dev/null || true)}"
echo "    描述文件: $PROFILE_NAME ($PROFILE_UUID)"
echo "    Team ID : ${TEAM:-（未识别）}"

PP_DIR="$HOME/Library/MobileDevice/Provisioning Profiles"
mkdir -p "$PP_DIR"
cp "$WORK/profile.mobileprovision" "$PP_DIR/$PROFILE_UUID.mobileprovision"

echo "==> 建立临时钥匙串并导入证书"
security create-keychain -p "$KC_PASS" "$KC"
security set-keychain-settings -lut 3600 "$KC"
security unlock-keychain -p "$KC_PASS" "$KC"
security import "$WORK/cert.p12" -k "$KC" -P "$IOS_P12_PASSWORD" \
  -T /usr/bin/codesign -A
security set-key-partition-list -S apple-tool:,apple:,codesign: \
  -s -k "$KC_PASS" "$KC" >/dev/null 2>&1 || true
security list-keychain -d user -s "$KC"

echo "==> 生成 ExportOptions.plist"
cat > "$WORK/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>ad-hoc</string>
  <key>signingStyle</key>
  <string>manual</string>
  <key>teamID</key>
  <string>${TEAM}</string>
  <key>provisioningProfiles</key>
  <dict>
    <key>${BUNDLE_ID}</key>
    <string>${PROFILE_NAME}</string>
  </dict>
  <key>stripSwiftSymbols</key>
  <true/>
  <key>compileBitcode</key>
  <false/>
  <key>uploadSymbols</key>
  <false/>
</dict>
</plist>
PLIST
plutil -lint "$WORK/ExportOptions.plist"

echo "==> 导出签名 IPA"
mkdir -p "$WORK/export"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportPath "$WORK/export" \
  -exportOptionsPlist "$WORK/ExportOptions.plist" \
  -quiet

SIGNED="$(find "$WORK/export" -name '*.ipa' -maxdepth 1 | head -1)"
[ -n "$SIGNED" ] || { echo "✗ 未产出 IPA" >&2; exit 1; }
mkdir -p "$(dirname "$OUT")"
cp "$SIGNED" "$OUT"

echo "==> 校验签名"
unzip -p "$OUT" "Payload/SmoothBili.app/embedded.mobileprovision" > "$WORK/embedded.mp" 2>/dev/null || true
if [ -s "$WORK/embedded.mp" ]; then
  echo "    ✓ 内含 embedded.mobileprovision"
else
  echo "    ⚠ 未找到描述文件，请人工确认"
fi
echo "    ✓ $OUT ($(stat -f%z "$OUT" 2>/dev/null || stat -c%s "$OUT") bytes)"
echo "      SHA256: $(shasum -a 256 "$OUT" | cut -d' ' -f1)"
