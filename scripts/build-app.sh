#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/SnapKit.app"
IDENTITY="${SNAPKIT_SIGN_IDENTITY:-SnapKit Local Signing}"

swift build -c "$CONFIG" --product SnapKit

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/$CONFIG/SnapKit" "$APP/Contents/MacOS/SnapKit"
cp "Resources/Info.plist" "$APP/Contents/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then
    cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
printf 'APPL????' > "$APP/Contents/PkgInfo"

# 自签名证书可能显示为“不受信任”，find-identity 不加 -v 才能列出来。
if security find-identity -p codesigning 2>/dev/null | grep -qF "$IDENTITY"; then
    if codesign --force --sign "$IDENTITY" --timestamp=none "$APP"; then
        echo "签名：$IDENTITY（固定证书）"
    else
        echo "固定证书签名失败，退回 ad-hoc"
        codesign --force --sign - "$APP"
    fi
else
    # 没有固定证书时退回 ad-hoc。ad-hoc 的 designated requirement 是 cdhash，
    # 每次重新编译都会变，屏幕录制授权会失效。
    codesign --force --sign - "$APP"
    echo "签名：ad-hoc（未找到 \"$IDENTITY\"，重编译后需要重新授权）"
fi

codesign -d -r- "$APP" 2>&1 | grep "designated" || true
echo "已生成 $APP"
