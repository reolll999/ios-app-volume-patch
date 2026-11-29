#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build"
OUTPUT_DYLIB="${BUILD_DIR}/AppAudioPatch.dylib"

mkdir -p "${BUILD_DIR}"

if ! SDK_PATH="$(xcrun --sdk iphoneos --show-sdk-path 2>/dev/null)"; then
  echo "❌ 未检测到 iOS SDK（需要安装 Xcode.app 并执行 sudo xcode-select -s /Applications/Xcode.app/Contents/Developer）。"
  echo "💡 如果不想在本机安装 Xcode，可使用 .github/workflows/build-dylib.yml 在 GitHub Actions 云端一键编译。"
  exit 1
fi

echo "🔨 使用 iOS SDK: ${SDK_PATH}"

clang \
  -arch arm64 \
  -isysroot "${SDK_PATH}" \
  -miphoneos-version-min=14.0 \
  -dynamiclib \
  -fobjc-arc \
  -O2 \
  -Wall \
  -install_name "@rpath/AppAudioPatch.dylib" \
  "${ROOT_DIR}/Sources/Vendor/fishhook.c" \
  "${ROOT_DIR}/Sources/PatchPreferences.m" \
  "${ROOT_DIR}/Sources/AudioSessionPatch.m" \
  "${ROOT_DIR}/Sources/AudioVolumePatch.m" \
  "${ROOT_DIR}/Sources/FloatingMixerUI.m" \
  "${ROOT_DIR}/Sources/PatchEntry.m" \
  -framework CoreFoundation \
  -framework Foundation \
  -framework UIKit \
  -framework CoreGraphics \
  -framework AVFoundation \
  -framework AudioToolbox \
  -framework CoreAudio \
  -framework QuartzCore \
  -o "${OUTPUT_DYLIB}"

codesign --force --sign - "${OUTPUT_DYLIB}"

echo "✅ 编译完成: ${OUTPUT_DYLIB}"
file "${OUTPUT_DYLIB}"
