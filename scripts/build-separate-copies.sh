#!/bin/zsh
# 1. Rebuild the Dock app (DerivedData Debug) WITHOUT the downgrade work,
#    from a copy of the tree, so the working tree is never touched.
# 2. Build "BetterWhisky Test" with its own bundle ID (own bottles, own settings)
#    in build/DowngradeTest.
set -euo pipefail
REPO=/Volumes/Dev/BetterWhisky
WORK=$REPO/build/separate-copies
DOCK_DIR=$(ls -d ~/Library/Developer/Xcode/DerivedData/Whisky-*/Build/Products/Debug | head -1)

# --test-only: skip step 1 and leave the Dock app alone.
if [[ "${1:-}" != "--test-only" ]]; then
if pgrep -f "Debug/BetterWhisky.app/Contents/MacOS" >/dev/null; then
  echo "BetterWhisky (Dock app) is running. Quit it first, then run this again."; exit 1
fi

echo "== 1/2 Dock app without the downgrade =="
rm -rf "$WORK/src"; mkdir -p "$WORK"
rsync -a --exclude build --exclude .build --exclude WhiskyKit/.build "$REPO/" "$WORK/src/"
cd "$WORK/src"
git checkout -- Whisky/Views/Programs/ModsSectionView.swift
rm -f WhiskyKit/Sources/WhiskyKit/Steam/SteamBranch.swift WhiskyKit/Tests/WhiskyKitTests/SteamBranchTests.swift
xcodebuild -project Whisky.xcodeproj -scheme Whisky -configuration Debug \
  -derivedDataPath "$WORK/dd-dock" build | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
ditto "$WORK/dd-dock/Build/Products/Debug/BetterWhisky.app" "$WORK/BetterWhisky.app.new"
rm -rf "$DOCK_DIR/BetterWhisky.app"
mv "$WORK/BetterWhisky.app.new" "$DOCK_DIR/BetterWhisky.app"
echo "Dock app restored: $DOCK_DIR/BetterWhisky.app"
fi

echo "== 2/2 BetterWhisky Test (separate app ID) =="
cd "$REPO"
xcodebuild -project Whisky.xcodeproj -scheme Whisky -configuration Debug \
  -derivedDataPath "$REPO/build/DowngradeTest" build | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
OUT="$REPO/build/BetterWhisky Test.app"
rm -rf "$OUT"
ditto "$REPO/build/DowngradeTest/Build/Products/Debug/BetterWhisky.app" "$OUT"
rm -rf "$OUT/Contents/PlugIns"   # the Finder thumbnail extension needs the real app ID
P="$OUT/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.thejaysmith.BetterWhisky.Test" "$P"
/usr/libexec/PlistBuddy -c "Set :CFBundleName BetterWhisky Test" "$P"
/usr/libexec/PlistBuddy -c "Delete :CFBundleDisplayName" "$P" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string BetterWhisky Test" "$P"
/usr/libexec/PlistBuddy -c "Delete :SUEnableAutomaticChecks" "$P" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :SUEnableAutomaticChecks bool false" "$P"
codesign --force --deep --sign - "$OUT"
echo "Test app ready: $OUT  (data in ~/Library/Containers/com.thejaysmith.BetterWhisky.Test)"
