#!/bin/sh
# 编译成最小的应用包: 麦克风和辅助功能权限因此记在「Local Agent IME」名下, 而不是终端名下。
# 要求 macOS 26 以上和 Xcode 或 Command Line Tools 里的 swiftc。签名是本机临时签名。
set -e
cd "$(dirname "$0")"
app="build/Local Agent IME.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos26.0" main.swift -o "$app/Contents/MacOS/local-agent-ime"
codesign --force --sign - "$app"
echo "编译好了: $(pwd)/$app"
