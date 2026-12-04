#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

pkill -x SnapKit 2>/dev/null || true
./scripts/build-app.sh

# 开发期直接装到 /Applications，方便从启动台/Dock 启动；
# 没有写权限时退回 ~/Applications（启动台同样会索引）。
if [ -w /Applications ]; then
    DEST="/Applications/SnapKit.app"
else
    mkdir -p "$HOME/Applications"
    DEST="$HOME/Applications/SnapKit.app"
fi

ditto "build/SnapKit.app" "$DEST"
open "$DEST"
echo "SnapKit 已安装到 $DEST 并启动。"
