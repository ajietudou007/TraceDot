#!/usr/bin/env bash
# 一键生成工程并编译到 iOS 模拟器。
# 需要 macOS + Xcode 15+；xcodegen 用 brew install xcodegen 安装。
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "没有找到 xcodegen：先执行 brew install xcodegen"
  exit 1
fi

echo "==> 生成 Xcode 工程"
xcodegen generate

echo "==> 编译（Debug · iPhone 模拟器）"
xcodebuild \
  -project Jidiandian.xcodeproj \
  -scheme Jidiandian \
  -configuration Debug \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  build

echo "==> 完成。真机运行：open Jidiandian.xcodeproj，Signing 里选自己的 Team 后 Command+R"
