# BetterWhisky Rosetta-Free (experimental)

BetterWhisky without Rosetta: Windows programs run on MetalSharp Wine (arm64 Wine with FEX). Needs an Apple silicon Mac and macOS 26.4 or later (for 32-bit programs).

## Install
1. Nothing else to install: MetalSharp Wine 11.0 is inside the app.
2. Drag **BetterWhisky Rosetta-Free** to Applications. It shares the normal app's data folder and app ID, so don't run both at once.
3. The app isn't notarized. Open it once, then choose **System Settings > Privacy & Security > Open Anyway**.

## Use
Create a new bottle, set up Windows Steam and play as in the normal build. Bottles made by the Intel runtime are left alone: create new ones. Graphics run on MetalSharp's own Direct3D (Mullion; DXVK when the bottle is set to DXVK). Automatic updates are off.

## Untested
Windows Steam sign-in, Among Us and Town of Us on this engine.
