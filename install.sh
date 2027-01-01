#!/bin/bash
# Build bản Release rồi cài vào /Applications, để app chạy không cần Xcode.
# Chạy lại lệnh này mỗi khi sửa code: bash ~/side-projects/MinuteLock/install.sh
set -euo pipefail
cd "$(dirname "$0")"

if [ -d /Applications/Xcode.app/Contents/Developer ]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

APP=/Applications/MinuteLock.app
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT

echo "Đang build bản Release, lần đầu có thể mất một lúc..."
xcodebuild -project MinuteLock.xcodeproj -scheme MinuteLock -configuration Release \
  -derivedDataPath "$BUILD" -allowProvisioningUpdates -quiet build

# Chỉ thay bản cũ khi build đã thành công.
pkill -x MinuteLock || true
sleep 1
rm -rf "$APP"
ditto "$BUILD/Build/Products/Release/MinuteLock.app" "$APP"
open "$APP"
echo "Xong. MinuteLock đã cài vào Applications và đang chạy."
