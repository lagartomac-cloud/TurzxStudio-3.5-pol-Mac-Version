#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$(cat Build/latest)"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/TurzxStudio" --test --png Build/Classic.png
clang -Wall Tests/usb_mock.c -framework IOKit -framework CoreFoundation -o Build/usb-test
Build/usb-test
