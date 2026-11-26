#!/bin/bash
# Experiment. Steam launch option:  "<this script>" %command%
# With a fresh request from BetterWhisky, runs that mod on Mach9, signed in
# through Hadron's Steam bridge. Otherwise runs Steam's own command (Hadron).
set -eu
M="$HOME/Library/Application Support/com.thejaysmith.BetterWhisky/Mach9"
request="$M/request.txt"   # line 1: Steam app id, line 2: the mod's game folder

# A request is used once, and ignored when old, so Play in Steam stays vanilla.
if [ -f "$request" ] && [ $(($(date +%s) - $(stat -f %m "$request"))) -lt 120 ] &&
    [ "$(sed -n 1p "$request")" = "${SteamAppId:-}" ]; then
    source_game="$(sed -n 2p "$request")"
    rm -f -- "$request"
else
    exec "$@"
fi

exec >> "$M/steam-wrap.log" 2>&1
echo "== $(date) mod: $source_game"

# The mod runs from a copy, so the profile itself is never changed. It is made
# again when the profile's installed-mods list changes.
name="$(basename "$(dirname "$source_game")")"
game="$M/games/$name"
if [ ! -d "$game" ] || [ "$source_game/.betterwhisky-mods.json" -nt "$game/.copied" ]; then
    [ ! -d "$game" ] || mv "$game" "$game.old-$(date +%s)"
    mkdir -p "$M/games"
    cp -cR "$source_game" "$game"
    touch "$game/.copied"
    # With this plugin on, the game shut Steam down before sign-in.
    plugin="$game/BepInEx/plugins/CorsacCosmetics.dll"
    [ ! -f "$plugin" ] || mv "$plugin" "$plugin.off"
fi
# BepInEx's console window is a process of its own, with a second Dock icon
# under the game's name. Its log file keeps the same lines.
config="$game/BepInEx/config/BepInEx.cfg"
[ ! -f "$config" ] || /usr/bin/perl -0pi -e 's/(\[Logging\.Console\].*?\nEnabled = )true/${1}false/s' "$config"

H="$HOME/Library/Application Support/Hadron"
D="$H/runtime/dist/lib/wine"
dll="$M/bridge"
mkdir -p "$dll/aarch64-windows" "$dll/aarch64-unix"
cp "$D/aarch64-windows/lsteamclient.dll" "$D/aarch64-windows/hadron-steam.exe" "$dll/aarch64-windows/"
cp "$D/aarch64-unix/lsteamclient.so" "$dll/aarch64-unix/"
# Mach9's Wine lacks Hadron's steamclient redirect, so the bridge also takes
# steamclient64's name.
cp "$D/aarch64-windows/lsteamclient.dll" "$dll/aarch64-windows/steamclient64.dll"
cp "$D/aarch64-unix/lsteamclient.so" "$dll/aarch64-unix/steamclient64.so"
S="$M/prefix/drive_c/Program Files (x86)/Steam"
mkdir -p "$S"
cp "$H/valve/bridge/tier0_s64.dll" "$H/valve/bridge/vstdlib_s64.dll" "$H/valve/bridge/steamclient.dll" "$S/"
cp "$D/aarch64-windows/lsteamclient.dll" "$S/steamclient64.dll"
cp "$D/aarch64-windows/hadron-steam.exe" "$S/steam.exe"

# The game's own entry in the Dock. Wine starts every Windows process from
# "wine.app" beside ntdll.so, so each game gets a clone of the engine (no extra
# disk space on APFS) whose ntdll.so looks for "game.app" instead: a bundle with
# the game's name and icon around a link to the signed loader, which stays
# untouched. "Town of Us- Mira" is the profile folder of "Town of Us: Mira".
title="${name//- /: }"
engine="$M/engines/$name"
unix="$engine/wine/lib/wine/aarch64-unix"
if [ ! -f "$engine/.ready-2" ]; then
    [ ! -d "$engine" ] || mv "$engine" "$engine.old-$(date +%s)"
    mkdir -p "$M/engines"
    cp -cR "$M/engine" "$engine"
    /usr/bin/perl -0pi -e 's{wine\.app/Contents/MacOS/wine}{game.app/Contents/MacOS/wine}g' "$unix/ntdll.so"
    grep -q 'game\.app/Contents/MacOS/wine' "$unix/ntdll.so"
    # Wine puts the game's square Windows icon over the bundle's. The same-length
    # selector below is one NSApplication also answers, so the bundle's stays.
    /usr/bin/perl -0pi -e 's{setApplicationIconImage:\0}{setAccessibilityElement:\0}g' "$unix/winemac.so"
    codesign --force --sign - "$unix/ntdll.so"
    codesign --force --sign - "$unix/winemac.so"
    touch "$engine/.ready-2"
fi
icon="$M/apps/$name.app/Contents/Resources/icon.icns"   # written by BetterWhisky
app="$unix/game.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
wine="$app/Contents/MacOS/wine"
ln -sfn ../../../wine.app/Contents/MacOS/wine "$wine"
[ ! -f "$icon" ] || cp "$icon" "$app/Contents/Resources/icon.icns"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>wine</string>
<key>CFBundleIdentifier</key><string>com.thejaysmith.BetterWhisky.game.$(printf '%s' "$name" | /sbin/md5 -q | cut -c1-12)</string>
<key>CFBundleName</key><string>game</string>
<key>CFBundleDisplayName</key><string>game</string>
<key>LSHasLocalizedDisplayName</key><true/>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>NSPrincipalClass</key><string>WineApplication</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSUIElement</key><true/>
<key>LSApplicationCategoryType</key><string>public.app-category.games</string>
<key>LSSupportsGameMode</key><true/>
</dict></plist>
PLIST
# The Dock shows the folder's name, "game", unless the bundle localises it: macOS
# does so only while CFBundleDisplayName matches the folder's name.
for language in Base en en-GB; do
    mkdir -p "$app/Contents/Resources/$language.lproj"
    printf 'CFBundleName = "%s";\nCFBundleDisplayName = "%s";\n' "$title" "$title" \
        > "$app/Contents/Resources/$language.lproj/InfoPlist.strings"
done
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app"

# Mac input, once per prefix: whole scroll-wheel steps (a trackpad's fractions
# make games far too sensitive), Command as Ctrl (so Command-V pastes) and
# Option as Alt.
if [ ! -f "$M/prefix/.mac-input-1" ]; then
    key='HKCU\Software\Wine\Mac Driver'
    for setting in UsePreciseScrolling=n LeftCommandIsCtrl=y RightCommandIsCtrl=y LeftOptionIsAlt=y RightOptionIsAlt=y; do
        WINEPREFIX="$M/prefix" WINELOADER="$wine" WINEDEBUG=-all "$wine" reg add "$key" \
            /v "${setting%=*}" /t REG_SZ /d "${setting#*=}" /f > /dev/null
    done
    touch "$M/prefix/.mac-input-1"
fi

insert=()
[ -z "${STEAM_DYLD_INSERT_LIBRARIES:-}" ] || insert=("DYLD_INSERT_LIBRARIES=$STEAM_DYLD_INSERT_LIBRARIES")
cd "$game"
exec env ${insert[@]+"${insert[@]}"} WINEPREFIX="$M/prefix" WINELOADER="$wine" WINEDLLPATH="$dll" WINEDEBUG=err+all \
    WINEDLLOVERRIDES="winhttp=n,b;d3d11,dxgi,d3d10core=b;steamclient64,lsteamclient=b" \
    STEAM_COMPAT_APP_ID="$SteamAppId" STEAM_COMPAT_DATA_PATH="$M" STEAM_COMPAT_INSTALL_PATH="$game" \
    STEAM_COMPAT_CLIENT_INSTALL_PATH="$HOME/Library/Application Support/Steam/Steam.AppBundle/Steam/Contents/MacOS" \
    "$wine" "$dll/aarch64-windows/hadron-steam.exe" \
    "Z:$(printf '%s' "$game/Among Us.exe" | tr '/' '\\')"
