#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
step="${1:-all}"
case "$step" in
  all|verify|test|release) ;;
  *) echo "Usage: bash Scripts/ci.sh [verify|test|release]" >&2; exit 2 ;;
esac
DEVELOPER_DIR="$(python3 Scripts/toolchain.py xcode)"
export DEVELOPER_DIR
xcodebuild -version
xcrun --sdk iphonesimulator --show-sdk-version
args=(-project Luma.xcodeproj -scheme Luma -sdk iphonesimulator CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO)
if [[ "$step" == all || "$step" == verify ]]; then
  swift test
  python3 Scripts/audit.py
fi
if [[ "$step" == all || "$step" == test ]]; then
  device="$(python3 Scripts/toolchain.py simulator)"
  mkdir -p Reports
  xcodebuild "${args[@]}" -destination "platform=iOS Simulator,id=$device" \
    -configuration Debug -parallel-testing-enabled NO -resultBundlePath "Reports/Test-$(date +%s).xcresult" test
fi
if [[ "$step" == all || "$step" == release ]]; then
  xcodebuild "${args[@]}" -destination 'generic/platform=iOS Simulator' -configuration Release build
fi
