//
//  WineMacAppearance.swift
//  WhiskyKit
//
//  This file is part of Whisky.
//
//  Whisky is free software: you can redistribute it and/or modify it under the terms
//  of the GNU General Public License as published by the Free Software Foundation,
//  either version 3 of the License, or (at your option) any later version.
//
//  Whisky is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
//  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
//  See the GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License along with Whisky.
//  If not, see https://www.gnu.org/licenses/.
//

import AppKit
import Foundation
import os.log

private let logger = Logger(subsystem: Bundle.whiskyBundleIdentifier, category: "WineMacAppearance")

/// An sRGB colour as Windows stores it under `Control Panel\Colors`.
struct WinColor: Equatable, Sendable {
    let red: Int
    let green: Int
    let blue: Int

    init(_ red: Int, _ green: Int, _ blue: Int) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// `"R G B"`, the form `Control Panel\Colors` holds.
    var registryString: String { "\(red) \(green) \(blue)" }

    /// The colour mixed `amount` (0...1) of the way toward `other`.
    func mixed(with other: WinColor, _ amount: Double) -> WinColor {
        func mix(_ lhs: Int, _ rhs: Int) -> Int { Int((Double(lhs) + (Double(rhs - lhs) * amount)).rounded()) }
        return WinColor(mix(red, other.red), mix(green, other.green), mix(blue, other.blue))
    }

    static let white = WinColor(255, 255, 255)
    static let black = WinColor(0, 0, 0)
    /// macOS's default (blue) accent.
    static let macBlue = WinColor(0, 122, 255)
}

/// The Mac's look, as far as Windows programs can follow it: light or dark,
/// and the accent colour.
struct MacAppearance: Equatable, Sendable {
    var isDark: Bool
    var accent: WinColor

    /// The appearance macOS is showing now.
    @MainActor
    static var current: MacAppearance {
        // Without an app (WhiskyCmd), the global setting says which mode is on.
        let isDark = NSApp.map { $0.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
            ?? (UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark")
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB).map {
            WinColor(
                Int(($0.redComponent * 255).rounded()),
                Int(($0.greenComponent * 255).rounded()),
                Int(($0.blueComponent * 255).rounded())
            )
        } ?? .macBlue
        return MacAppearance(isDark: isDark, accent: accent)
    }
}

/// Windows' system colours and theme switches, set to match the Mac.
///
/// Classic Win32 controls (buttons, menus, list views, dialogs, scroll bars)
/// draw with the `Control Panel\Colors` palette, which by default is
/// Windows 2000 grey and navy. These values follow macOS's own window,
/// control and text colours, with the accent colour for selection and focus,
/// so a Windows program sits next to Mac apps instead of looking like 1999.
/// The `Personalize` switches tell programs and Wine's dark theme support
/// which mode to draw in.
enum MacAppearanceRegistry {
    static let colorsKey = #"HKEY_CURRENT_USER\Control Panel\Colors"#
    static let personalizeKey =
        #"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"#
    /// Wine's Mac driver. `UsePreciseScrolling` hands programs every
    /// fraction of a trackpad swipe, momentum included, so apps that scroll by
    /// fractions (browsers, Steam's windows, most Windows apps) glide like Mac
    /// apps. Games get whole steps instead, through ``GameRetinaRegistry``.
    static let macDriverKey = #"HKEY_CURRENT_USER\Software\Wine\Mac Driver"#

    /// macOS's window, control and text greys for one mode.
    private struct Palette {
        let window, text, face, menu, gray, border, shadow, highlight, light: WinColor

        init(isDark: Bool) {
            if isDark {
                (window, text) = (WinColor(30, 30, 30), WinColor(223, 223, 223))
                (face, menu) = (WinColor(50, 50, 50), WinColor(40, 40, 40))
                (gray, border) = (WinColor(128, 128, 128), WinColor(70, 70, 70))
                (shadow, highlight, light) = (WinColor(24, 24, 24), WinColor(80, 80, 80), WinColor(64, 64, 64))
            } else {
                (window, text) = (WinColor.white, WinColor(29, 29, 31))
                (face, menu) = (WinColor(236, 236, 236), WinColor(246, 246, 246))
                (gray, border) = (WinColor(160, 160, 160), WinColor(200, 200, 200))
                (shadow, highlight, light) = (WinColor(190, 190, 190), .white, WinColor(245, 245, 245))
            }
        }
    }

    /// Each system colour Windows names, for `appearance`.
    static func colors(for appearance: MacAppearance) -> [(name: String, color: WinColor)] {
        let accent = appearance.accent
        let base = Palette(isDark: appearance.isDark)
        let (window, text, face, menu) = (base.window, base.text, base.face, base.menu)
        let (gray, border) = (base.gray, base.border)
        let (shadow, highlight, light) = (base.shadow, base.highlight, base.light)
        return [
            ("ActiveBorder", border),
            ("ActiveTitle", face),
            ("AppWorkSpace", face),
            ("Background", appearance.isDark ? WinColor(20, 20, 20) : WinColor(220, 220, 220)),
            ("ButtonAlternateFace", face),
            ("ButtonDkShadow", appearance.isDark ? .black : WinColor(128, 128, 128)),
            ("ButtonFace", face),
            ("ButtonHilight", highlight),
            ("ButtonLight", light),
            ("ButtonShadow", shadow),
            ("ButtonText", text),
            ("GradientActiveTitle", face),
            ("GradientInactiveTitle", face),
            ("GrayText", gray),
            ("Hilight", accent),
            ("HilightText", .white),
            ("HotTrackingColor", accent),
            ("InactiveBorder", border),
            ("InactiveTitle", face),
            ("InactiveTitleText", gray),
            ("InfoText", text),
            ("InfoWindow", menu),
            ("Menu", menu),
            ("MenuBar", menu),
            ("MenuHilight", accent),
            ("MenuText", text),
            ("Scrollbar", appearance.isDark ? WinColor(43, 43, 43) : WinColor(245, 245, 245)),
            ("TitleText", text),
            ("Window", window),
            ("WindowFrame", border),
            ("WindowText", text)
        ]
    }

    /// A `.reg` that sets the palette and the light/dark switches.
    static func registryDocument(for appearance: MacAppearance) -> String {
        let light = appearance.isDark ? 0 : 1
        var lines = ["Windows Registry Editor Version 5.00", "", "[\(colorsKey)]"]
        lines += colors(for: appearance).map { "\"\($0.name)\"=\"\($0.color.registryString)\"" }
        lines += [
            "",
            "[\(personalizeKey)]",
            "\"AppsUseLightTheme\"=dword:0000000\(light)",
            "\"SystemUsesLightTheme\"=dword:0000000\(light)",
            "\"ColorPrevalence\"=dword:00000000",
            "\"EnableTransparency\"=dword:00000001",
            "",
            "[\(macDriverKey)]",
            "\"UsePreciseScrolling\"=\"y\"",
            ""
        ]
        return lines.joined(separator: "\r\n")
    }

    /// Whether the prefix already holds `appearance`, read from `user.reg`
    /// without starting Wine. The window, selection and light-theme values
    /// together tell one mode and accent from another.
    static func isApplied(_ appearance: MacAppearance, bottleURL: URL) -> Bool {
        let palette = Dictionary(uniqueKeysWithValues: colors(for: appearance).map { ($0.name, $0.color) })
        for name in ["Window", "Hilight", "ButtonFace"] {
            guard WineRegistryFile.readValue(bottleURL: bottleURL, key: colorsKey, valueName: name)
                == palette[name]?.registryString
            else {
                return false
            }
        }
        let light = WineRegistryFile.readValue(
            bottleURL: bottleURL, key: personalizeKey, valueName: "AppsUseLightTheme"
        )
        guard WineRegistryFile.readValue(bottleURL: bottleURL, key: macDriverKey, valueName: "UsePreciseScrolling")
            == "y"
        else {
            return false
        }
        return light == "dword:0000000\(appearance.isDark ? 0 : 1)"
    }
}

/// Retina mode and whole scroll steps for games.
///
/// A game such as Among Us moves a list one whole step for every scroll
/// event, so the fractions of a precise trackpad swipe send it flying. With
/// `UsePreciseScrolling` off, the Mac driver adds a swipe up into whole
/// wheel steps for that game only.
///
/// With the Mac driver's `RetinaMode` off, a program draws at half the
/// screen's pixel count and macOS stretches it up: soft at rest and smeared
/// in motion. On for a whole bottle, every Windows app's text halves in
/// size. So it goes on per game executable, under `AppDefaults`, which games
/// (drawing their own full-screen UI) are fine with.
enum GameRetinaRegistry {
    static func key(for executable: String) -> String {
        #"HKEY_CURRENT_USER\Software\Wine\AppDefaults\"# + executable + #"\Mac Driver"#
    }

    /// The games a launch starts: the executables Steam is asked to start,
    /// and the program itself when it sits in a Steam game folder.
    static func gameExecutables(program: URL, descendants: [URL]) -> [String] {
        let isSteamGame = program.path(percentEncoded: false).lowercased().contains("/steamapps/common/")
        let urls = descendants + (isSteamGame ? [program] : [])
        var names: [String] = []
        for name in urls.map(\.lastPathComponent)
        where name.lowercased().hasSuffix(".exe")
            && SteamLibrary.isGameExecutable(name, besideChromium: false)
            && !names.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            names.append(name)
        }
        return names
    }

    /// A game still to set up, and whether its Retina mode is still unset.
    struct Pending: Equatable {
        let name: String
        let setsRetina: Bool
    }

    /// The games of `names` whose scrolling isn't set yet. A `RetinaMode` the
    /// user or a fix already set, either way, is kept.
    static func pending(_ names: [String], bottleURL: URL) -> [Pending] {
        names.compactMap { name in
            let read = { WineRegistryFile.readValue(bottleURL: bottleURL, key: key(for: name), valueName: $0) }
            guard read("UsePreciseScrolling") == nil else { return nil }
            return Pending(name: name, setsRetina: read("RetinaMode") == nil)
        }
    }

    static func registryDocument(for games: [Pending]) -> String {
        var lines = ["Windows Registry Editor Version 5.00", ""]
        for game in games {
            lines.append("[\(key(for: game.name))]")
            if game.setsRetina { lines.append("\"RetinaMode\"=\"y\"") }
            lines += ["\"UsePreciseScrolling\"=\"n\"", ""]
        }
        return lines.joined(separator: "\r\n")
    }
}

extension Wine {
    /// Turns Retina mode on for the games a launch starts, once per game.
    @MainActor
    static func syncGameRetina(
        program: URL, descendants: [URL], bottle: Bottle, importer: RegistryImporter
    ) async {
        let names = GameRetinaRegistry.gameExecutables(program: program, descendants: descendants)
        guard !names.isEmpty else { return }
        let bottleURL = bottle.url
        let pending = await Task.detached(priority: .userInitiated) {
            GameRetinaRegistry.pending(names, bottleURL: bottleURL)
        }.value
        guard !pending.isEmpty else { return }
        do {
            try await importer(GameRetinaRegistry.registryDocument(for: pending), bottle)
            logger.info("Retina mode and whole scroll steps for \(pending.count) game(s) in '\(bottle.settings.name)'")
        } catch {
            logger.error("Game Retina sync failed for '\(bottle.settings.name)': \(error.localizedDescription)")
        }
    }

    /// Sets Windows' colours and light/dark mode to match the Mac before a
    /// program starts, when they don't already.
    ///
    /// Runs on every launch so a bottle follows the Mac when the user switches
    /// appearance or accent colour. When nothing changed it costs a read of
    /// `user.reg`; it never fails a launch.
    @MainActor
    static func syncMacAppearance(
        bottle: Bottle,
        appearance: MacAppearance = .current,
        importer: RegistryImporter = { try await importRegistry(document: $0, bottle: $1) }
    ) async {
        let bottleURL = bottle.url
        let applied = await Task.detached(priority: .userInitiated) {
            MacAppearanceRegistry.isApplied(appearance, bottleURL: bottleURL)
        }.value
        guard !applied else {
            return
        }
        do {
            try await importer(MacAppearanceRegistry.registryDocument(for: appearance), bottle)
            logger.info("Matched '\(bottle.settings.name)' to the Mac's \(appearance.isDark ? "dark" : "light") look")
        } catch {
            logger.error("Mac appearance sync failed for '\(bottle.settings.name)': \(error.localizedDescription)")
        }
    }

    /// The font aliases, then the Mac look: the registry a program reads once
    /// as it starts.
    @MainActor
    static func syncLaunchPresentation(
        bottle: Bottle, importer: RegistryImporter, program: URL? = nil, descendants: [URL] = []
    ) async {
        await syncCJKFontReplacements(bottle: bottle, importer: importer)
        await syncMacAppearance(bottle: bottle, importer: importer)
        if let program {
            await syncGameRetina(program: program, descendants: descendants, bottle: bottle, importer: importer)
        }
    }
}
