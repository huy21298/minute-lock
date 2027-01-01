#!/bin/bash
# Đóng gói MinuteLock thành file dist/MinuteLock.dmg.
# Cách dùng: bash ~/side-projects/MinuteLock/package.sh
set -euo pipefail
cd "$(dirname "$0")"

if [ -d /Applications/Xcode.app/Contents/Developer ]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "Đang build bản Release..."
xcodebuild -project MinuteLock.xcodeproj -scheme MinuteLock -configuration Release \
  -derivedDataPath "$WORK/build" -allowProvisioningUpdates -quiet build

# Trong file dmg có app và lối tắt tới Applications, để kéo thả là cài xong.
mkdir -p "$WORK/dmg" dist
ditto "$WORK/build/Build/Products/Release/MinuteLock.app" "$WORK/dmg/MinuteLock.app"
ln -s /Applications "$WORK/dmg/Applications"

echo "Đang tạo file dmg..."
hdiutil create -volname MinuteLock -srcfolder "$WORK/dmg" -ov -format UDZO -quiet dist/MinuteLock.dmg
open -R dist/MinuteLock.dmg
echo "Xong: $(pwd)/dist/MinuteLock.dmg"
