# BetterWhisky Rosetta-Free (experimental)

Among Us and Town of Us: Mira without Rosetta or a VM. Needs an Apple silicon Mac, macOS 27 or later, and Among Us on your Steam account.

**Not tested on a clean Mac.** The automated setup is new and has not been run from start to finish.

## Install
1. Open the DMG and drag **BetterWhisky Rosetta-Free** to Applications. It uses the same data folder and app ID as normal BetterWhisky, so don't run both at once.
2. The app isn't notarized. Open it once, then choose **System Settings > Privacy & Security > Open Anyway**.
3. Choose **Set Up** when asked (or **BetterWhisky > Set Up Rosetta-Free…**). Terminal opens.

## What setup does
Installs Steam for Mac, Hadron 0.3.3 (**changes and re-signs Steam**) and Mach9 0.4.0, adds the Among Us launch option (backup: `localconfig.vdf.before-betterwhisky`), then signs plain Among Us in once.

## What you do
Confirm setup, sign in to Steam, install Among Us when asked, allow Hadron if macOS asks, and press Return after each of your steps. If it stops, fix what it says and run it again.

Then create or pick a mod in BetterWhisky and press Play. Don't run Windows Steam on the same account: it signs Steam for Mac out.

## Untested
The full setup, creating bottles and mod profiles on a new Mac, sign-in with the per-game Dock engine, Mac scrolling and key settings, and the second Dock icon fix. Mods other than Town of Us: Mira are untested. Automatic updates are off.

## Remove
Clear Among Us's Launch Options in Steam, run `/Applications/Hadron.app/Contents/MacOS/Hadron uninstall`, and delete `~/Library/Application Support/com.thejaysmith.BetterWhisky/Mach9`.
