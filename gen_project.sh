#!/usr/bin/env bash
# 生成 Xcode 工程：需要先安装 xcodegen（macOS: brew install xcodegen）
set -euo pipefail

cd "$(dirname "$0")"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "未找到 xcodegen。macOS 安装：brew install xcodegen"
  echo "Windows 可先装 WSL 再执行：sudo apt install xcodegen"
  exit 1
fi

xcodegen generate
echo "已生成 MaomaoProxy.xcodeproj，用 Xcode 打开即可。"
