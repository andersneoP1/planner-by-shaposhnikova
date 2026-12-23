#!/usr/bin/env bash
set -euo pipefail
DEVELOPER_DIR="$(python3 Scripts/toolchain.py xcode)"
export DEVELOPER_DIR
xcodebuild -version
xcrun --sdk iphonesimulator --show-sdk-version
swift test
xcodegen generate
python3 Scripts/audit.py
device="$(python3 Scripts/toolchain.py simulator)"
mkdir -p Reports
args=(-project Luma.xcodeproj -scheme Luma -sdk iphonesimulator CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO)
xcodebuild "${args[@]}" -destination "platform=iOS Simulator,id=$device" \
  -configuration Debug -resultBundlePath "Reports/Test-$(date +%s).xcresult" test
xcodebuild "${args[@]}" -destination 'generic/platform=iOS Simulator' -configuration Release build
