#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"
mkdir -p .build
run="$(mktemp -d "$root/.build/ci.XXXXXX")"
arch="$(uname -m)"

xcodebuild -version
xcrun swift --version
sw_vers
printf 'Arquitectura anfitriona: %s\nResultados: %s\n' "$arch" "$run"

common=(-project FaroFur.xcodeproj -scheme FaroFur
    -destination "platform=macOS,arch=$arch"
    -derivedDataPath "$root/.build/xcode"
    -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO)

xcodebuild "${common[@]}" -configuration Debug build | tee "$run/debug.log"
xcodebuild "${common[@]}" -configuration Release ONLY_ACTIVE_ARCH=NO 'ARCHS=arm64 x86_64' build \
    | tee "$run/release.log"
xcodebuild "${common[@]}" -configuration Debug -parallel-testing-enabled NO \
    -resultBundlePath "$run/FaroFurTests.xcresult" test | tee "$run/tests.log"

app="$root/.build/xcode/Build/Products/Release/FaroFur.app"
xcrun lipo "$app/Contents/MacOS/FaroFur" -verify_arch arm64 x86_64
xcrun lipo "$app/Contents/Frameworks/Sparkle.framework/Sparkle" -verify_arch arm64 x86_64
test -s "$app/Contents/Resources/Sparkle-LICENSE.txt"
plutil -extract LSUIElement raw -expect bool "$app/Contents/Info.plist" | grep -qx true
plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist" | grep -qx '13.0'
printf '\nRelease y Sparkle universales (arm64/x86_64), LSUIElement y macOS 13.0 verificados.\n'
