#!/bin/bash
# Builds the Rosetta-free experiment and its DMG. Publishes nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${OUT:-$PWD/build/rosetta-free}"
derived="${DERIVED:-$out/derived}"
mkdir -p "$out"
echo "==> Building (full log: $out/build.log)"
xcodebuild -project Whisky.xcodeproj -scheme Whisky -configuration Release \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath "$derived" \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=YES BW_BLOCK_ROSETTA=YES \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build 2>&1 |
    tee "$out/build.log" |
    awk '/^(CompileSwiftSources|SwiftDriver |Ld |CodeSign |PhaseScriptExecution)/ { print $1, $2; fflush() } /error:|BUILD (SUCCEEDED|FAILED)/ { print; fflush() }'

app="$derived/Build/Products/Release/BetterWhisky.app"
[ -d "$app" ] || { echo "App not found: $app"; ls "$(dirname "$app")"; exit 1; }
echo "==> Checking the app"
codesign --verify --deep --strict "$app"
[ "$(/usr/libexec/PlistBuddy -c 'Print :BWBlockRosetta' "$app/Contents/Info.plist")" = YES ]
for file in setup.command mach9-steam-wrap.sh launch-option.pl; do
    find "$app" -path "*RosettaFree/$file" | grep . 
done

echo "==> Making the DMG"
stage="$(mktemp -d)"
trap 'rm -rf -- "$stage"' EXIT
ditto "$app" "$stage/BetterWhisky Rosetta-Free.app"
cp ROSETTA_FREE.md "$stage/Read Me.md"
ln -s /Applications "$stage/Applications"
dmg="$out/BetterWhisky-Rosetta-Free.dmg"
hdiutil create -volname "BetterWhisky Rosetta-Free" -srcfolder "$stage" -ov -format UDZO "$dmg"
shasum -a 256 "$dmg"
echo "==> Done: $dmg (nothing was published)"
