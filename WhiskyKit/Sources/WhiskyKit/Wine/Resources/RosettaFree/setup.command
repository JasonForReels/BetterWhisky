#!/bin/bash
# Experiment: sets up Rosetta-free Among Us for BetterWhisky. Safe to run again:
# finished steps are skipped. You sign in to Steam yourself.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
M="$HOME/Library/Application Support/com.thejaysmith.BetterWhisky/Mach9"
STEAM="$HOME/Library/Application Support/Steam"
H="$HOME/Library/Application Support/Hadron"
APPID=945360

STEAM_URL="https://cdn.cloudflare.steamstatic.com/client/installer/steam.dmg"
STEAM_TEAM=MXGJJ98X76
HADRON_URL="https://github.com/Broyojo/hadron/releases/download/v0.3.3/Hadron-0.3.3.dmg"
HADRON_SHA=8069ae6ecebdee78ef5f9b989480152b876c4bc798148957c421985bec4038e4
HADRON_TEAM=3288VRMQE7
MACH9_URL="https://github.com/athei/mach9/releases/download/v0.4.0/wine-v0.4.0-macos-arm64.tar.xz"
MACH9_SHA=3b81aac9b93d5652872673b400769ec525f3bc2f1f7e2ec82c9f851d0a0db05d

step() { printf '\n==> %s\n' "$1"; }
fail() { printf '\nSetup stopped: %s\nFix that, then run setup again.\n' "$1"; exit 1; }
pause() { printf '\n%s\nPress Return when done. ' "$1"; read -r _; }

tmp="$(mktemp -d)"
mounted=""
cleanup() {
    [ -z "$mounted" ] || hdiutil detach "$mounted" -quiet || true
    rm -rf -- "$tmp"
}
trap cleanup EXIT

download() { # url file
    curl --fail --location --progress-bar --proto '=https' -o "$2" "$1" || fail "download failed: $1"
}
check_sha() {
    [ "$(shasum -a 256 "$1" | cut -d' ' -f1)" = "$2" ] || fail "$(basename "$1") doesn't match its expected checksum"
}
install_dmg_app() { # dmg app-name team-id
    mounted="$tmp/mount"
    mkdir -p "$mounted"
    hdiutil attach "$1" -nobrowse -mountpoint "$mounted" || fail "couldn't open $(basename "$1")"
    codesign --verify --deep --strict -R="anchor apple generic and certificate leaf[subject.OU] = \"$3\"" \
        "$mounted/$2" || fail "$2 isn't signed by its expected developer"
    ditto "$mounted/$2" "/Applications/$2"
    hdiutil detach "$mounted" -quiet
    mounted=""
}
steam_running() { pgrep -x steam_osx > /dev/null; }
quit_steam() {
    steam_running || return 0
    echo "Closing Steam..."
    open "steam://exit"
    for _ in $(seq 60); do steam_running || return 0; sleep 1; done
    fail "Steam is still open. Quit it from its menu"
}

cat <<INTRO
BetterWhisky Rosetta-free setup (experimental)

This will, if not already done:
  - install Steam for Mac (from Valve)
  - install Hadron 0.3.3, which CHANGES AND RE-SIGNS your Steam app
  - install the Mach9 engine (about 130 MB)
  - add a launch option to Among Us in Steam (your settings file is backed up)
  - sign plain Among Us in once, which mods need

You sign in to Steam yourself, and you need to own Among Us.
By continuing you choose to install this third-party software.
INTRO
printf '\nContinue? [y/N] '
read -r answer
[ "$answer" = y ] || [ "$answer" = Y ] || exit 0

[ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ] || fail "this needs an Apple silicon Mac"
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 27 ] || fail "this needs macOS 27 or later"

step "Steam for Mac"
if [ ! -d /Applications/Steam.app ]; then
    download "$STEAM_URL" "$tmp/steam.dmg"
    install_dmg_app "$tmp/steam.dmg" Steam.app "$STEAM_TEAM"
fi
open -a /Applications/Steam.app
pause "Sign in to Steam. Wait until your Library appears."
ls "$STEAM"/userdata/*/config/localconfig.vdf > /dev/null 2>&1 || fail "Steam isn't signed in yet"

step "Hadron"
if [ ! -d /Applications/Hadron.app ]; then
    download "$HADRON_URL" "$tmp/hadron.dmg"
    check_sha "$tmp/hadron.dmg" "$HADRON_SHA"
    install_dmg_app "$tmp/hadron.dmg" Hadron.app "$HADRON_TEAM"
fi
hadron=/Applications/Hadron.app/Contents/MacOS/Hadron
if ! "$hadron" status | grep -q 'is set up'; then
    echo "If macOS asks, allow Hadron under System Settings > Privacy & Security > App Management."
    quit_steam
    "$hadron" setup || fail "Hadron couldn't set up Steam"
    "$hadron" status | grep -q 'is set up' || fail "Hadron says Steam isn't set up"
fi

step "Mach9 engine"
if [ ! -x "$M/engine/wine/bin/wine" ]; then
    download "$MACH9_URL" "$tmp/mach9.tar.xz"
    check_sha "$tmp/mach9.tar.xz" "$MACH9_SHA"
    mkdir -p "$tmp/engine" "$M/engine"
    tar -xf "$tmp/mach9.tar.xz" -C "$tmp/engine"
    mv "$tmp/engine/wine" "$M/engine/wine"
fi
mkdir -p "$M"
cp "$here/mach9-steam-wrap.sh" "$M/steam-wrap.sh"
chmod 755 "$M/steam-wrap.sh"

step "Among Us"
game="$STEAM/steamapps/common/Among Us"
manifest="$STEAM/steamapps/appmanifest_$APPID.acf"
installed() { grep -Eq '"StateFlags"[[:space:]]+"4"' "$manifest" 2>/dev/null && [ -f "$game/Among Us.exe" ]; }
if ! installed; then
    open -a /Applications/Steam.app
    sleep 10
    open "steam://install/$APPID"
    pause "In Steam, install Among Us and wait for the download to finish."
    installed || fail "Among Us isn't fully installed (is it in Steam's default library?)"
fi
[ ! -f "$game/winhttp.dll" ] || fail "Steam's Among Us has a mod loader in it. Remove it, or verify the game files in Steam"

step "Steam launch option"
quit_steam
for config in "$STEAM"/userdata/*/config/localconfig.vdf; do
    [ -f "$config.before-betterwhisky" ] || cp -p "$config" "$config.before-betterwhisky"
    result=0
    /usr/bin/perl "$here/launch-option.pl" "$config" "$APPID" "$M/steam-wrap.sh" || result=$?
    case $result in
        0) ;;
        3) fail "Among Us already has its own launch option. Clear it in Steam > Among Us > Properties" ;;
        *) fail "couldn't edit Steam's settings" ;;
    esac
done
open -a /Applications/Steam.app
pause "Wait for Steam to open and show your Library."

step "First sign-in with plain Among Us"
if [ ! -f "$M/.first-sign-in" ]; then
    for file in dist/lib/wine/aarch64-windows/lsteamclient.dll dist/lib/wine/aarch64-unix/lsteamclient.so; do
        [ -f "$H/runtime/$file" ] && continue
        pause "Hadron isn't finished. Press Play on Among Us in Steam once, then quit the game."
        [ -f "$H/runtime/$file" ] || fail "Hadron's files are missing"
        break
    done
    copy="$M/first-sign-in/Among Us/Among Us"
    if [ ! -d "$copy" ]; then
        mkdir -p "$(dirname "$copy")"
        cp -cR "$game" "$copy" 2>/dev/null || cp -R "$game" "$copy"
    fi
    touch "$tmp/started"
    printf '%s\n%s\n' "$APPID" "$copy" > "$M/request.txt"
    open "steam://rungameid/$APPID"
    echo "Among Us is starting. The first start can take several minutes."
    echo "Waiting for it to sign in (up to 15 minutes)..."
    signed_in=""
    for _ in $(seq 180); do
        if find "$M/prefix/drive_c/users" -name Player.log -newer "$tmp/started" \
            -exec grep -q 'Platform Login is success' {} \; -print 2>/dev/null | grep -q .; then
            signed_in=1
            break
        fi
        sleep 5
    done
    [ -n "$signed_in" ] || fail "Among Us didn't sign in. The log is $M/steam-wrap.log"
    touch "$M/.first-sign-in"
    echo "Signed in. You can quit Among Us."
fi

step "Done"
echo "Create or pick an Among Us mod in BetterWhisky and press Play."
