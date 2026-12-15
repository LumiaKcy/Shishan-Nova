#!/bin/sh
# 打包正式 APK：默认只含 arm64，传 universal 则包含全部架构。
set -eu
cd "$(dirname "$0")/.."
case "${1:-arm64}" in
  arm64) export SHISHAN_ARM64_ONLY=1; platforms=android-arm64 ;;
  universal) export SHISHAN_ARM64_ONLY=0; platforms=android-arm,android-arm64,android-x64 ;;
  *) echo "Usage: $0 [arm64|universal]" >&2; exit 2 ;;
esac
flutter build apk --release --target-platform="$platforms"
