//
//  MacAppearanceTests.swift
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

import Foundation
import Testing
@testable import WhiskyKit

@Suite("Mac appearance registry")
struct MacAppearanceTests {
    let accent = WinColor(255, 45, 85)

    @Test("Selection uses the Mac accent colour in both modes")
    func accentIsSelection() {
        for isDark in [false, true] {
            let colors = Dictionary(
                uniqueKeysWithValues: MacAppearanceRegistry.colors(for: .init(isDark: isDark, accent: accent))
                    .map { ($0.name, $0.color) }
            )
            #expect(colors["Hilight"] == accent)
            #expect(colors["MenuHilight"] == accent)
        }
    }

    @Test("Dark mode turns the light-theme switches off and darkens windows")
    func darkDocument() {
        let doc = MacAppearanceRegistry.registryDocument(for: .init(isDark: true, accent: accent))
        #expect(doc.contains(#""AppsUseLightTheme"=dword:00000000"#))
        #expect(doc.contains(#""Window"="30 30 30""#))
        #expect(doc.contains(#""UsePreciseScrolling"="y""#))
    }

    @Test("A prefix that already matches is left alone; a mode change is not")
    func appliedCheck() throws {
        let bottle = FileManager.default.temporaryDirectory.appending(path: "mac-look-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: bottle, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: bottle) }
        let look = MacAppearance(isDark: false, accent: accent)
        let colors = MacAppearanceRegistry.colors(for: look).map { "\"\($0.name)\"=\"\($0.color.registryString)\"" }
        let reg = (["WINE REGISTRY Version 2", "", #"[Control Panel\\Colors] 1700000000"#] + colors + [
            "", #"[Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize] 1700000000"#,
            #""AppsUseLightTheme"=dword:00000001"#,
            "", #"[Software\\Wine\\Mac Driver] 1700000000"#, #""UsePreciseScrolling"="y""#, ""
        ]).joined(separator: "\n")
        try reg.write(to: bottle.appending(path: "user.reg"), atomically: true, encoding: .utf8)
        #expect(MacAppearanceRegistry.isApplied(look, bottleURL: bottle))
        #expect(!MacAppearanceRegistry.isApplied(.init(isDark: true, accent: accent), bottleURL: bottle))
    }
}

@Suite("Game Retina mode")
struct GameRetinaTests {
    @Test("Steam's game executables and a program in a Steam game folder get Retina mode")
    func picksGames() {
        let game = URL(fileURLWithPath: "/b/drive_c/Program Files (x86)/Steam/steamapps/common/Among Us/Among Us.exe")
        let steam = URL(fileURLWithPath: "/b/drive_c/Program Files (x86)/Steam/steam.exe")
        #expect(GameRetinaRegistry.gameExecutables(program: steam, descendants: [game]) == ["Among Us.exe"])
        #expect(GameRetinaRegistry.gameExecutables(program: game, descendants: []) == ["Among Us.exe"])
        #expect(GameRetinaRegistry.gameExecutables(program: steam, descendants: []).isEmpty)
    }

    @Test("A game's own RetinaMode is kept; its scrolling is still set")
    func respectsExisting() throws {
        let bottle = FileManager.default.temporaryDirectory.appending(path: "retina-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: bottle, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: bottle) }
        let reg = """
        WINE REGISTRY Version 2

        [Software\\\\Wine\\\\AppDefaults\\\\Among Us.exe\\\\Mac Driver] 1700000000
        "RetinaMode"="n"

        """
        try reg.write(to: bottle.appending(path: "user.reg"), atomically: true, encoding: .utf8)
        let pending = GameRetinaRegistry.pending(["Among Us.exe", "Other.exe"], bottleURL: bottle)
        #expect(pending == [.init(name: "Among Us.exe", setsRetina: false), .init(name: "Other.exe", setsRetina: true)])
        let doc = GameRetinaRegistry.registryDocument(for: pending)
        #expect(doc.components(separatedBy: "RetinaMode").count == 2)
        #expect(doc.components(separatedBy: #""UsePreciseScrolling"="n""#).count == 3)
    }
}
