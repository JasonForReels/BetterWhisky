#!/bin/bash
# Prototype: configure and build a native arm64 macOS Wine. Experimental, not for release.
# Needs: brew install llvm lld bison
# Usage: scripts/prototype-arm64-wine.sh [work-dir]
set -euo pipefail

WORK="${1:-build/arm64-wine}"
REF="${WINE_REF:-wine-11.19}"
mkdir -p "$WORK"
WORK="$(cd "$WORK" && pwd)"

PATH="$(brew --prefix bison)/bin:$(brew --prefix llvm)/bin:$(brew --prefix lld)/bin:$PATH"
export PATH

[ -d "$WORK/src" ] || git clone --depth 1 --branch "$REF" \
    https://gitlab.winehq.org/wine/wine.git "$WORK/src"

mkdir -p "$WORK/obj"
cd "$WORK/obj"
# Graphics, audio and TLS libraries are left out: first prove the loader runs.
[ -f Makefile ] || MACOSX_DEPLOYMENT_TARGET=15.0 "$WORK/src/configure" \
    --enable-archs=aarch64 --without-x --without-freetype --without-gnutls
make -j"$(sysctl -n hw.ncpu)" 2>&1 | tee "$WORK/make.log"

# Smoke test with a throwaway prefix.
WINEPREFIX="$WORK/prefix" ./wine cmd /c ver
