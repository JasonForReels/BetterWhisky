#!/bin/bash
# Builds the Rosetta-free experiment and its DMG. Publishes nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${OUT:-$PWD/build/rosetta-free}"
derived="${DERIVED:-$out/derived}"
mkdir -p "$out"
# The last build's engine copy would make Xcode's signing read all of it.
rm -rf "$derived/Build/Products/Release/BetterWhisky.app/Contents/Resources/MetalSharp-Wine.app"
echo "==> [1/5] Building (full log: $out/build.log)"
xcodebuild -project Whisky.xcodeproj -scheme Whisky -configuration Release \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath "$derived" \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=YES BW_BLOCK_ROSETTA=YES \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= ENABLE_HARDENED_RUNTIME=NO build 2>&1 |
    tee "$out/build.log" |
    awk '/^(CompileSwiftSources|SwiftDriver |Ld |CodeSign |PhaseScriptExecution)/ { print $1, $2; fflush() } /error:|BUILD (SUCCEEDED|FAILED)/ { print; fflush() }'

app="$derived/Build/Products/Release/BetterWhisky.app"
[ -d "$app" ] || { echo "App not found: $app"; ls "$(dirname "$app")"; exit 1; }
# MetalSharp Wine goes inside the app, so nothing is downloaded on first open.
# Its own signature (MetalSharp's Developer ID, with the inner loader's
# provisioning profile) is kept; only the outer app is re-signed around it.
MSW_VERSION=11.0
MSW_SHA=5e826677c423d95484dc03174d68581cba36dac8cfa79ec9f4234503476752b5
msw_zip="${MSW_ZIP:-$out/MetalSharp-Wine-$MSW_VERSION-arm64.zip}"
echo "==> [2/5] Adding MetalSharp Wine $MSW_VERSION"
[ -f "$msw_zip" ] || curl --fail --location --progress-bar -o "$msw_zip" \
    "https://github.com/metalsharp/MetalSharp-Wine/releases/download/v$MSW_VERSION/MetalSharp-Wine-$MSW_VERSION-arm64.zip"
[ "$(shasum -a 256 "$msw_zip" | cut -d' ' -f1)" = "$MSW_SHA" ] || { echo "MetalSharp Wine zip checksum mismatch"; exit 1; }
rm -rf "$app/Contents/Resources/MetalSharp-Wine.app"
ditto -x -k "$msw_zip" "$app/Contents/Resources"
codesign --verify --deep --strict \
    -R='anchor apple generic and certificate leaf[subject.OU] = "TQK8H7V7RP"' "$app/Contents/Resources/MetalSharp-Wine.app"
codesign --force --sign - "$app"

echo "==> [3/5] Checking the app's signature (a few minutes)"
codesign --verify --deep --strict "$app"
[ "$(/usr/libexec/PlistBuddy -c 'Print :BWBlockRosetta' "$app/Contents/Info.plist")" = YES ]

echo "==> [4/5] Checking that the app starts (a test copy opens for a few seconds)"
"$app/Contents/MacOS/BetterWhisky" > "$out/launch.log" 2>&1 &
pid=$!
sleep 6
kill -0 "$pid" 2>/dev/null || { echo "The app quit on launch:"; head -5 "$out/launch.log"; exit 1; }
kill "$pid"
echo "The app started"

echo "==> [5/5] Making the DMG"
stage="$(mktemp -d)"
trap 'rm -rf -- "$stage"' EXIT
ditto "$app" "$stage/BetterWhisky Rosetta-Free.app"
cp ROSETTA_FREE.md "$stage/Read Me.md"
ln -s /Applications "$stage/Applications"
dmg="$out/BetterWhisky-Rosetta-Free.dmg"
# -puppetstrings reports PERCENT:n lines, shown here as a live percentage.
hdiutil create -puppetstrings -volname "BetterWhisky Rosetta-Free" -srcfolder "$stage" -ov -format UDZO "$dmg" |
    awk -F: '/^PERCENT:/ { if ($2 >= 0) { printf "\r    %5.1f%%", $2; fflush() } } /^created:/ { print "\n" $0 }'

shasum -a 256 "$dmg"
echo "==> Done: $dmg (nothing was published)"
