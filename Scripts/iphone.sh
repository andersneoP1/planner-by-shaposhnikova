#!/usr/bin/env bash
# Produce a single unsigned app for local signing. Use the checked-in Xcode project.
set -euo pipefail
cd "$(dirname "$0")/.."
DEVELOPER_DIR="$(python3 Scripts/toolchain.py iphone)"
export DEVELOPER_DIR
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
derived="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/Luma-iphone.XXXXXXXX")"
xcodebuild -project Luma.xcodeproj -scheme Luma -configuration Release \
  -derivedDataPath "$derived" -destination 'generic/platform=iOS' -sdk iphoneos \
  -quiet ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" CODE_SIGN_ENTITLEMENTS="" DEVELOPMENT_TEAM="" \
  APP_ID=com.andersneop1.luma GROUP_CAPABLE=NO CLOUD_CAPABLE=NO \
  CURRENT_PROJECT_VERSION="${GITHUB_RUN_NUMBER:-1}" build

app="$derived/Build/Products/Release-iphoneos/Luma.app"
xcrun vtool -show-build "$app/Luma"
python3 Scripts/ipa.py pack "$app" Exports/Luma.ipa
(cd Exports && shasum -a 256 Luma.ipa > Luma.ipa.sha256 && shasum -a 256 -c Luma.ipa.sha256)
