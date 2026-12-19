#!/bin/sh
# 编译。要求 macOS 26 以上和 Xcode 或 Command Line Tools 里的 swiftc。
set -e
cd "$(dirname "$0")"
mkdir -p build
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos26.0" main.swift -o build/hold-to-talk
echo "编译好了: $(pwd)/build/hold-to-talk"
