<div align="center">

  # BetterWhisky

  **Windows games, at home on your Mac.** Steam, your other Windows games and one-click mods,
  in one app.

  <a href="https://github.com/JasonForReels/BetterWhisky/releases/latest"><img alt="Download BetterWhisky for Mac" src="https://img.shields.io/badge/Download_for_Mac-0a84ff?style=for-the-badge"></a>

  <a href="#install"><img alt="Install" src="https://img.shields.io/badge/Install-2b2b2b?style=flat-square"></a>
  <a href="#1-set-up-steam"><img alt="1. Set up Steam" src="https://img.shields.io/badge/1._Set_up_Steam-2b2b2b?style=flat-square"></a>
  <a href="#2-install-games-or-other-windows-programs"><img alt="2. Install games" src="https://img.shields.io/badge/2._Install_games-2b2b2b?style=flat-square"></a>
  <a href="#3-play"><img alt="3. Play" src="https://img.shields.io/badge/3._Play-2b2b2b?style=flat-square"></a>
  <a href="#4-add-mods-with-profiles"><img alt="4. Add mods" src="https://img.shields.io/badge/4._Add_mods-2b2b2b?style=flat-square"></a>
  <a href="#play-town-of-us-mira-step-by-step"><img alt="Town of Us: Mira guide" src="https://img.shields.io/badge/Town_of_Us:_Mira_guide-c0392b?style=flat-square"></a>
  <a href="#change-a-bottles-settings"><img alt="Bottle settings" src="https://img.shields.io/badge/Bottle_settings-2b2b2b?style=flat-square"></a>

  <sub>A fork of <a href="https://github.com/frankea/Whisky">frankea/Whisky</a>, which continues
  <a href="https://github.com/whisky-app/whisky">Whisky</a>. Not affiliated with either.
  · <a href="https://whisky.jasonforreels.com">Website</a></sub>

</div>

<img alt="BetterWhisky Library: Among Us with the profile button beside Play, and LevelImposter, StellarRoles, Town of Us: Mira and BetterCrewLink under Recently Played" src="./images/screenshots/library.png">

*Each mod profile gets its own card, with its mod's logo. The button beside Play picks which profile to play.*

## Install

1. Download `BetterWhisky-<version>.dmg` from the [latest release](https://github.com/JasonForReels/BetterWhisky/releases/latest).
   It's signed and notarised by Apple.
2. Open the DMG and drag **BetterWhisky** into **Applications**, then open it from there.
3. On first launch, BetterWhisky sets itself up: it will install Rosetta 2 if your Mac doesn't have
   it and downloads the Wine engine (about 480 MB). This only happens once.

BetterWhisky updates itself after that. When a new version is out, it offers to install it.

## Requirements

- Apple Silicon Mac, macOS Sequoia 15.0 or later
- Rosetta 2 (installed during first-run setup)
- About 1.5 GB for the Wine engine, plus your bottles and games

## How to use BetterWhisky

### 1. Set up Steam

You don't need to make a bottle or download `SteamSetup.exe` yourself: **Set Up** does it.

1. Open BetterWhisky and click **Set Up** (on the Bottles tab, or **+** at the top right once you
   have a bottle).
2. Choose **Games**, then **Steam**. BetterWhisky makes a bottle, installs Steam and opens it.
   (Epic Games is coming soon.)
3. Sign in to Steam. You sign in to Steam directly; BetterWhisky doesn't see or store your password.

A **bottle** is its own Windows setup on your Mac. Games installed in it share its settings.

### 2. Install games or other Windows programs

- **Steam games:** install them in Steam as you would on Windows. They appear in BetterWhisky's
  **Library** tab on their own.
- **Other programs:** click **+** → **Apps and other programs**, name the bottle, keep
  **Windows 10** unless the program says otherwise, and click **Create**. Then open the bottle in
  the **Bottles** tab, click **▶ Run…** and choose the program's installer, or drag the `.exe`
  onto the BetterWhisky window.

To keep a program handy, pin it: **Bottles** → your bottle → **Pin Program**.

### 3. Play

- In the **Library**, click a game, or hover it and click **▶**. Steam games start through
  Steam, so you stay signed in.
- **Search** finds games, mods and bottles as you type.
- Right-click a card for **Mods…**, **Configure Bottle**, or, for a pinned program,
  **Show in Finder** and **Remove Pin**.

### 4. Add mods with profiles

Mods live in **profiles**, like profiles on a streaming service. Each profile is its own copy of
the game with whichever mods you pick, all loading together: StellarRoles with LevelImposter,
Town of Us: Mira on its own, or all three.

1. In the **Library**, hover a game that supports mods and click the **gear**, or right-click it
   and choose **Mods…**.
2. Click **New Profile** and name it.
3. Click **Add Mod** on the profile: pick a built-in mod, **From GitHub…** (paste the mod's
   link), or **From Files or Folders…** (`.zip`s, `.dll`s or whole mod folders). **Add Several
   Mods…** lets you tick several at once, and **New Profile** can start with mods ticked. You can
   also drop any of those onto the profile.
4. BetterWhisky shows what it will install before it changes anything. A new mod never replaces
   files another mod in the profile put there.

Each mod in a profile has its own on/off switch. To play, press **Play** on the profile, use the
profile button beside **Play** on the Library banner, or right-click a game and choose
**Play With**. Mods update themselves; a profile's **⋯** menu copies, renames or removes it.

**Share the game install (experimental).** By default each profile is its own copy of the game.
To keep only the mods in each profile, turn on **Share the game install** in the game's Mods
options (or **Share the Game Install** in one profile's **⋯** menu). Profiles then use the game
Steam installed and add only their own mods, which saves disk space. It works best for profiles on
the current game version: a profile that needs an older version still keeps its own older files.

### Play Town of Us: Mira, step by step

1. Check your Mac: Apple menu → **About This Mac**. You need an **M1, M2, M3** or newer chip and
   **macOS 15 Sequoia** or newer.
2. Download BetterWhisky (see [Install](#install)), move it to Applications, and open it. Let the
   first-time setup finish.
3. Click **Set Up** → **Games** → **Steam**, and wait while it creates the bottle and installs
   Steam.
4. Sign in to Steam. You sign in to Steam directly; BetterWhisky doesn't see or store your password.
5. Install **Among Us** from your Steam library.
6. In BetterWhisky's **Library**, hover the Among Us card and click the **gear**.
7. Click **New Profile** and name it (for example *TownOfUs: Mira*).
8. Click **Add Mod** and choose **Town of Us: Mira**. Wait for it to download and install, then
   click **Done**.
9. Launch the **TownOfUs: Mira** tile.

The first time, BetterWhisky opens plain Among Us briefly to sign in to your account, closes it,
then starts Town of Us: Mira. The BetterWhisky pop-up shows its progress.

### Change a bottle's settings

**Bottles** → your bottle → **Bottle Configuration**. Settings are grouped like System Settings:
General (Windows version, Wine), Graphics & Display, Audio, Controllers & Input, Game Launchers,
Performance, Windows Components and Diagnostics & Repair. Control Panel, Registry Editor and
Wine Configuration are under **Windows Tools**.

If a game won't start, **Diagnostics & Repair** has a guided troubleshooter and can read the
game's crash log.

## What BetterWhisky adds

- **Profiles with any mix of mods.** Pick a profile like on a streaming service, and every mod
  in it loads together, each with its own switch. Add mods from GitHub, a `.zip`, a `.dll` or a
  whole folder; switch profiles from the Library banner.
- **Mods that keep their own account start signed in.** Before Play, any mod that keeps its own
  copy of the game's account save gets yours, so it doesn't stop on the Privacy Policy screen.
- **Mods from GitHub in one click.** Built-in presets (Town of Us: Mira and The Other Roles for
  Among Us), or paste any GitHub repo. BetterWhisky takes the **latest release**, reads the
  install steps from its **release notes and README**, and shows you the plan before it
  changes anything. Dropping a `.zip` or `.dll` works too.
- **Dependencies installed for you.** Other mods a README says it needs (Reactor, MiraAPI, …)
  come from their own latest releases; Windows runtimes (Visual C++, .NET, XNA) go in through
  winetricks.
- **Each mod keeps the game version it was made for.** A mod installs into its own copy of the
  game (an instant APFS clone, so no extra space until Steam changes the original). When Steam
  updates the game, the regular card plays the new version and the modded card keeps working on
  the old one until the mod catches up.
- **Plays through Steam, so you stay signed in.** Games like Among Us only sign you in when Steam
  starts them. BetterWhisky sets Steam up once, then Steam starts whichever version you picked.
- **Mods update themselves.** BetterWhisky checks for new releases. When one supports the
  current game, it downloads it and moves the mod onto the new game; until then it leaves it be.
  A release made for a different game version is refused with a clear reason.
- **Faster modded starts.** Steam starts in the background when BetterWhisky opens, and mod
  code is pre-compiled on your Mac with Microsoft's crossgen2. Together they took a modded
  Among Us start from about 3½ minutes to under 2.
- **A loading screen that tells the truth.** Each stage is read from the log it writes:
  Steam signing in, Steam starting the game, the mod loading (with a plugin count), the game
  opening.

<p>
  <img width="420" alt="Mod profiles: LevelImposter, Stellar (StellarRoles, on) and Town of Us: Mira, with New Profile" src="./images/screenshots/mod-settings.png">
  &nbsp;
  <img width="420" alt="Loading screen for Among Us with Town of Us: Mira" src="./images/screenshots/loading.png">
</p>

*Left: a game's mod profiles. Right: a modded start, stage by stage.*

## How a modded start works

<details>
<summary>How Play starts a modded game</summary>

```text
Play  →  Steam (already running)  →  launch script picks the version  →  BepInEx loads the mod  →  game
```

1. The mod lives in `steamapps/common/<Game> Mods/<Mod>/game`, a frozen copy of the game with
   the mod installed into it.
2. Steam's launch option for the game is set once to a small BetterWhisky script. The script
   starts the modded copy when a mod is selected, and the game Steam installed when not.
3. BepInEx needs Wine to use the mod's `winhttp.dll`; BetterWhisky sets that on the game so
   Steam launches carry it.

</details>

## Memory

<details>
<summary>Memory use on an 8 GB Mac</summary>

Measured with Town of Us: Mira at the Among Us menu on an 8 GB Mac:

| | Memory |
| --- | --- |
| Modded Among Us | ~2.0 GB |
| Steam's built-in browser (runs even when Steam is hidden) | ~2.2–2.4 GB |
| Steam client, helpers and Wine | ~0.5 GB |
| **Total** | **~4.9 GB** |

The mod's .NET runtime runs in conserve-memory mode (on by default, under **Reduce memory use**
in a game's mod settings). BetterWhisky never pauses or closes Wine or Steam processes to save
memory: it saves little and makes games crash.

</details>

## Building

<details>
<summary>Build it yourself with Xcode</summary>

To build BetterWhisky yourself instead of downloading it, use Xcode:

```sh
git clone https://github.com/JasonForReels/BetterWhisky.git
cd BetterWhisky
brew install swiftlint
xcodebuild -project Whisky.xcodeproj -scheme Whisky -configuration Release build
```

On first launch it downloads the Wine runtime (about 480 MB). BetterWhisky uses its own app ID
(`com.thejaysmith.BetterWhisky`), so it runs beside Whisky without sharing bottles; use
**File → Import Bottle** to bring one over.

</details>

## Known issues

- **Telemetry** is off unless you opt in during setup; if you do, events go to the upstream
  project's analytics.
- The Library needs a manual refresh after installing a mod.
- Steam's window can draw blank under the current Wine runtime on macOS 27
  ([frankea/Whisky#248](https://github.com/frankea/Whisky/issues/248)); waiting usually helps.
- Mods are tested with Among Us (Town of Us: Mira). Other games and mod loaders may need presets.

## Everything else from Whisky

<details>
<summary>Everything kept from frankea/Whisky</summary>

BetterWhisky keeps all of frankea/Whisky: the Wine 11.19 engine built from CrossOver's sources,
DXMT and DXVK graphics, Game Porting Toolkit support, the game library, launcher compatibility
(Steam, Epic, EA App, Rockstar, Battle.net), the `whisky` command line tool, controller options
and stability diagnostics. Its guides still apply:
[Steam](docs/SteamCompatibility.md), [launchers](docs/LauncherTroubleshooting.md),
[stability](docs/StabilityTroubleshooting.md), [runtime dependencies](docs/DEPENDENCIES.md).

</details>

## Credits

BetterWhisky is built on [frankea/Whisky](https://github.com/frankea/Whisky) by
[@frankea](https://github.com/frankea), which continues [Whisky](https://github.com/whisky-app/whisky)
by [Isaac Marovitz](https://github.com/IsaacMarovitz). It also relies on:

- [winecx-gptk](https://github.com/dappermint/winecx-gptk) by dappermint, and [msync](https://github.com/marzent/wine-msync) by marzent
- [DXVK-macOS](https://github.com/Gcenx/DXVK-macOS), [DXMT](https://github.com/3Shain/dxmt) and [MoltenVK](https://github.com/KhronosGroup/MoltenVK)
- [BepInEx](https://github.com/BepInEx/BepInEx), which the Among Us mods use to load
- [crossgen2](https://github.com/dotnet/runtime) from .NET, for pre-compiling mods
- Mods: [Town of Us: Mira](https://github.com/AU-Avengers/TOU-Mira) by AU-Avengers and
  [The Other Roles](https://github.com/TheOtherRolesAU/TheOtherRoles) by TheOtherRolesAU
- [CrossOver](https://www.codeweavers.com/crossover) by CodeWeavers and WineHQ, and D3DMetal by Apple


Licensed under the [GNU General Public License v3](LICENSE).
