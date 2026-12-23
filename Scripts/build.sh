#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../Sources"
B=../Build
mkdir -p "$B"
export CLANG_MODULE_CACHE_PATH="$(cd .. && pwd)/Build/cache"
TMP=$(mktemp -d /private/tmp/turzx.XXXXXXXX)
APP="$TMP/Turzx Studio.app"

C="$APP/Contents"
mkdir -p "$C"/{Resources,Frameworks,MacOS}
cp -X ../Resources/layout.json ../Resources/TurzxMonitor.icns ../Licenses/*.txt "$C/Resources/"
lib="${LIBUSB_PATH:-../Libraries/libusb-1.0.dylib}"
if [[ ! -f "$lib" && -z "${LIBUSB_PATH:-}" ]] && command -v brew >/dev/null; then
    lib="$(brew --prefix libusb)/lib/libusb-1.0.dylib"
fi
[[ -f "$lib" ]] || { echo "Install libusb or set LIBUSB_PATH to an arm64 libusb dylib." >&2; exit 1; }
lipo -verify_arch arm64 "$lib"
cp -X -f "$lib" "$C/Frameworks/"
L="$C/Frameworks/libusb-1.0.dylib"
install_name_tool -id @rpath/libusb-1.0.dylib "$L"
codesign -fs - "$L"
cat > "$C/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>TurzxStudio</string>
<key>CFBundleIdentifier</key><string>org.turzxstudio.mac</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>CFBundleName</key><string>Turzx Studio</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>TurzxMonitor.icns</string>
<key>CFBundleVersion</key><string>2000000001</string>
<key>CFBundleShortVersionString</key><string>2.1</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>NSRemovableVolumesUsageDescription</key><string>Measure available space on the selected external drive.</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
clang -target arm64-apple-macos14.0 -O2 -Wall -c Hardware.c -o "$B/Hardware.o"
swiftc -target arm64-apple-macos14.0 -swift-version 5 -parse-as-library -import-objc-header Hardware.h *.swift "$B/Hardware.o" "$L" -framework IOKit -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "$C/MacOS/TurzxStudio"
codesign -fs - "$APP"
codesign --verify --deep --strict "$APP"
echo "$APP" > "$B/latest"
echo "Built $APP"
