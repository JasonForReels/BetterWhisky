# Changelog

What changed in each BetterWhisky release. Downloads are on the
[releases page](https://github.com/JasonForReels/BetterWhisky/releases).

BetterWhisky is a fork of [frankea/Whisky](https://github.com/frankea/Whisky). Changes from
before the fork, up to Whisky 3.10.2, are in [docs/WHISKY-CHANGELOG.md](docs/WHISKY-CHANGELOG.md).

## [Unreleased]

### Added
- **Games come to the front when they open,** like on Windows. When you press **Play**, the game's
  window comes forward the moment it opens and BetterWhisky minimizes to the Dock, so you no
  longer have to click the game to reach it. The first time, macOS asks whether BetterWhisky may
  control System Events: allow it, so BetterWhisky can bring the game forward.
- **Town of Us: Mira's own loading screen.** The mod's "Among Us is loading" splash now takes over
  from BetterWhisky's loading screen as soon as it opens, in front of everything, and the game
  comes forward once the splash closes. Until then, BetterWhisky's screen shows **Loading game:
  its loading screen opens next**. Other games and mods keep the step-by-step screen as before.
- **A close button** on the loading screen, like Steam's. It closes the screen only; the game keeps
  starting.

### Fixed
- **Steam stuck on its spinner.** Steam's sign-in and main windows never loaded when started from
  BetterWhisky. A setting it was started with (`STEAM_RUNTIME=0`) now stops current Steam from
  opening its window under Wine, so it's no longer set.
- **Set Up stuck on "Sign in to Steam".** After you signed in, setup waited for Steam to close so
  it could restart it in the background, and Steam under Wine ignores that request. Setup now
  goes straight on to loading your library, and closes Steam itself if it won't close in a minute.
- **Solid-colour game window after plugging in or unplugging a monitor.** BetterWhisky now restarts
  Wine when your displays change: quietly when nothing of yours is open, and it asks first when
  programs are open. Turn it off with **Restart Wine when displays change** in a bottle's
  **Graphics & Display** settings.

### Changed
- **Virtual Desktop** shows in the Display section's Simple mode, not only under Advanced.
- **One game install for all profiles** (was **Share the game install**) is now the first option
  in a game's Mods window, not at the bottom.

## [1.6.0] - 2026-12-17

### Added
- **Share the game install (experimental).** Profiles can keep only their own mods (BepInEx,
  plugins, config) instead of a full copy of the game. BetterWhisky builds the profile's game
  folder from the installed game plus those mods, linking the game's files instead of copying
  them. Turn it on for every profile of a game with **Share the game install** in a game's Mods
  options, or for one profile from its **⋯** menu. It's off by default, and turning it off gives
  the profile its own copy of the game again, with its mods kept.

### Known limits
- A profile that uses an older game version for its mod keeps the files that differ from the
  installed game, so it saves little space. The saving is biggest when a profile is on the
  current game version.
- A shared profile is rebuilt from the installed game each time it starts, so it follows Among Us
  updates, except for files its mod keeps on an older game version.

## [1.5.2] - 2026-12-09

### Changed
- **One Set Up button.** In the Library, **Set Up Steam** is now **Set Up**, like on the Bottles
  tab, and it asks which launcher you want: **Steam**, or **Epic Games** (Coming Soon).
- **The README's setup steps** match: **Set Up** → **Games** → **Steam** makes the bottle and
  installs Steam, with no `SteamSetup.exe` to download yourself.

## [1.5.1] - 2026-12-06

### Fixed
- **BetterCrewLink's settings button is back.** macOS's title bar covered the one BetterCrewLink
  draws itself, settings button and all. It now has its own title bar, as on Windows.
- **BetterCrewLink's overlay is see-through** over the game, instead of a black window.

Both apply the next time BetterCrewLink starts, with no need to reinstall it.

## [1.5.0] - 2026-12-03

### Added
- **Mods get the Among Us version they need, by themselves.** When you add a mod like
  Town of Us, BetterWhisky checks which Among Us version it supports, from the mod's README and
  release notes, and from when the mod came out compared with the game's last update. If the
  game is newer, it downloads the previous version from Steam into the mod's profile only. The
  main game stays on the latest version.
- **Mods update by themselves**, in the Mods section and on the Library tile, which shows an
  **Update** button and **Updating** while it works. After an update, or after Among Us updates,
  the profile moves up to the new game once the mod supports it.
- **Real version names.** Among Us shows as "19.1.0 (2026.12.1)" instead of only the date in
  its files, with which versions Steam has. Names come from the Among Us wiki.
- **Use Previous Version** and **Use Latest Version** in a game's Mods section, for when an
  update came too early.
- **One Set Up button.** Making a bottle first asks what it's for: games (Steam, Epic Games
  coming soon) or apps and other programs.
- Windows apps use your Mac's colours and light or dark appearance.

### Changed
- Program icons in BetterWhisky have the shape of Mac app icons.
- The first start of a mod explains that Among Us will ask you to accept its privacy policy,
  confirm your age and sign in, once.

### Fixed
- Library tiles of mod profiles show the mod's logo again.
- Steam setup no longer hangs when Steam freezes before showing its sign-in window after
  updating itself, and closes Mac Steam and other bottles' Steam first, so they don't sign each
  other out.

## [1.4.3] - 2026-11-28

### Fixed
- Switching versions of a mod from GitHub got rid of the switch there

## [1.4.2] - 2026-11-27

### Added
- **Pick the release and file when adding from GitHub.** The install window lists recent
  releases, betas included, and every `.zip` and `.dll` in each, so you can take the zip a mod
  prefers over its `.dll`.
- **Change Version…** in a GitHub mod's menu in a profile switches it to any other release.
- Each profile keeps **its own game settings**, put back when you press Play.

### Fixed
- Mods that put files outside `BepInEx/plugins` now get an on/off switch in their profile.
- The mod's game settings were reset to the plain game's whenever its account had to be set up
  again before Play.
- Updating or reinstalling a mod no longer replaces or removes its BepInEx config files.

## [1.4.1] - 2026-11-25

### Added
- **Update notifications.** When a new version is out while you're busy, BetterWhisky shows a
  macOS notification, like Software Update does, with an **Install** button. It never
  interrupts what you're doing. The red badge on the Dock icon and **Install Update…** in the
  menu are still there.

## [1.4.0] - 2026-11-25

### Added
- **Mod profiles, like a streaming service.** Make a profile, then add any mods to it: each
  profile is its own copy of the game, and every mod in it loads together, each with its own
  on/off switch. A new profile starts as a clean copy of the game.
- Profile tiles show the mod's logo (StellarRoles, Town of Us: Mira, LevelImposter), with a
  green **On** pill on the profile Play starts.
- **Play With**: the button beside Play on the Library banner, and **Play With** when you
  right-click a game, start whichever profile you pick.
- **Add Several Mods…**: tick known mods and pick files or folders, and they install one after
  another. **New Profile** can start with mods ticked.
- Mods can be added from a **whole folder** (like StellarRoles), as well as from GitHub, a
  `.zip` or a `.dll`. **From Files or Folders…** takes several at once.
- StellarRoles logo on its Library card and profile.

### Changed
- A new mod never replaces files another mod in the same profile put there.
- The compatibility check explains that shared text files, like `changelog.txt`, are
  harmless, and warns when two role mods (Town of Us, StellarRoles, The Other Roles…) share a
  profile, with how to undo it.
- The launch screen says when a mod's first start takes a few minutes.

### Fixed
- Mods that keep their own copy of the game's account save get yours before Play, so they no
  longer stop on the Privacy Policy ("I understand") screen.

## [1.3.0] - 2026-11-24

### Added
- **Steam Store** tab with trending games, top sellers and search, and a full-window game page
  with key art, details and screenshots.
- **Buy** opens Steam's own store page inside the app: it signs in first when needed, adds the
  game to the cart, and checkout stays on Steam's page. After the receipt, **Install** queues
  the game in the Steam bottle with no Wine window.
- Mod add-ons: companion apps that start with the game (BetterCrewLink), compatibility checks
  before an add-on goes in, and 7-Zip extraction, with BetterCrewLink and LevelImposter logos.

## [1.2.0] - 2026-11-24

### Added
- Mod profiles: several modded copies of one game, each with its own add-ons. Make one from an
  existing profile, rename it and switch between them.
- On/off switches for add-ons, which park their files instead of deleting them.

### Changed
- Add-on mods install into the modded copy's BepInEx plugins folder.

### Fixed
- Play signs in to Steam when needed instead of failing silently.

## [1.1.1] - 2026-11-23

### Changed
- DXMT is the recommended graphics backend, and modded copies of a game get its files too.

## [1.1.0] - 2026-11-23

### Added
- **Steam Library** tab: every game you own, from the Steam client, with install and uninstall.
- One-click Steam setup, which shows only Steam's sign-in.
- A game's recommended setup is applied after install and before Play.
- Steam Library Play asks which version (plain or modded) to start.

### Changed
- Top tab navigation: Library, Bottles and Search in the title bar.
- Bottle Configuration as category pages, a new-bottle sheet, and one grouped bottle screen
  with its actions in the toolbar.
- The game account is connected during mod setup, with a first-launch screen, by giving the
  mod a signed-in save instead of running the plain game.
- Winetricks installs use the bottle's sync mode.

## [1.0.0] - 2026-11-23

The first BetterWhisky release.

### Added
- **One-click mods from GitHub**: built-in presets (Town of Us: Mira, The Other Roles) or any
  GitHub repo. BetterWhisky reads the latest release and its install steps, installs the
  dependencies it needs, and shows the plan first. Dropping a `.zip` or `.dll` works too.
- Each mod gets a version-frozen copy of the game (an instant APFS clone) and its own Library
  card, and plays through Steam so you stay signed in.
- Mods update themselves when a release supports the current game.
- Faster modded starts: Steam warms up in the background and mod code is pre-compiled on your
  Mac. A loading screen shows each stage.
- Modded games use .NET's conserve-memory mode.
- Game page with artwork, Play and Mods.
- New app icon, the website, and BetterWhisky's own update feed, links and app ID.

### Fixed
- The command line tool looked for bottles in the old Whisky container.

[1.5.1]: https://github.com/JasonForReels/BetterWhisky/releases/tag/v1.5.1
[1.5.0]: https://github.com/JasonForReels/BetterWhisky/releases/tag/v1.5.0
[1.4.3]: https://github.com/JasonForReels/BetterWhisky/releases/tag/v1.4.3
[1.4.2]: https://github.com/JasonForReels/BetterWhisky/releases/tag/v1.4.2
[1.4.1]: https://github.com/JasonForReels/BetterWhisky/releases/tag/v1.4.1
[1.4.0]: https://github.com/JasonForReels/BetterWhisky/releases/tag/v1.4.0
[1.3.0]: https://github.com/JasonForReels/BetterWhisky/releases/tag/v1.3.0
[1.2.0]: https://github.com/JasonForReels/BetterWhisky/releases/tag/v1.2.0
[1.1.1]: https://github.com/JasonForReels/BetterWhisky/releases/tag/v1.1.1
[1.1.0]: https://github.com/JasonForReels/BetterWhisky/releases/tag/v1.1.0
[1.0.0]: https://github.com/JasonForReels/BetterWhisky/releases/tag/v1.0.0
