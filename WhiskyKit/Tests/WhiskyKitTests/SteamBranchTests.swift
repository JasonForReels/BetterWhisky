//
//  SteamBranchTests.swift
//  WhiskyKitTests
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

struct SteamBranchTests {
    let withConfig = """
    "AppState"
    {
    \t"appid"\t\t"945360"
    \t"StateFlags"\t\t"4"
    \t"UserConfig"
    \t{
    \t\t"language"\t\t"english"
    \t}
    \t"MountedConfig"
    \t{
    \t\t"BetaKey"\t\t"other"
    \t}
    }

    """

    let bare = """
    "AppState"
    {
    \t"appid"\t\t"945360"
    \t"StateFlags"\t\t"4"
    }

    """

    @Test func switchesToPreviousAndBack() {
        #expect(SteamBranch.betaKey(in: withConfig) == nil)
        let previous = SteamBranch.settingBetaKey(SteamBranch.previous, in: withConfig)
        #expect(SteamBranch.betaKey(in: previous) == "public-previous")
        #expect(previous.contains("\"language\""))
        #expect(previous.contains("\"StateFlags\"\t\t\"6\""))
        // MountedConfig is Steam's own record and stays as it is.
        #expect(previous.contains("\"other\""))
        let back = SteamBranch.settingBetaKey(nil, in: previous)
        #expect(SteamBranch.betaKey(in: back) == nil)
        #expect(back.contains("\"other\""))
    }

    @Test func addsUserConfigWhenMissing() throws {
        let previous = SteamBranch.settingBetaKey(SteamBranch.previous, in: bare)
        #expect(SteamBranch.betaKey(in: previous) == "public-previous")
        #expect(previous.hasSuffix("}\n"))
        #expect(SteamBranch.betaKey(in: SteamBranch.settingBetaKey(SteamBranch.previous, in: previous))
            == "public-previous")
        #expect(previous.components(separatedBy: "BetaKey").count == 2)
    }

    @Test func comparesGameVersions() {
        #expect(ModGameVersion.isOlder("2024.11.26", than: "2025.3.4s"))
        #expect(ModGameVersion.isOlder("2026.9.9", than: "2026.9.29"))
        #expect(!ModGameVersion.isOlder("2026.9.29", than: "2026.9.29s"))
        #expect(!ModGameVersion.isOlder("2026.10.1", than: "2026.9.29"))
    }

    @Test func refreshesProfileCopyKeepingMods() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let game = root.appending(path: "Among Us")
        let copy = root.appending(path: "profile/game")
        for folder in [game.appending(path: "Among Us_Data"), copy.appending(path: "Among Us_Data"),
                       copy.appending(path: "BepInEx")] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data("new".utf8).write(to: game.appending(path: "GameAssembly.dll"))
        try Data("2026.12.1".utf8).write(to: game.appending(path: "Among Us_Data/globalgamemanagers"))
        try Data("old".utf8).write(to: copy.appending(path: "GameAssembly.dll"))
        try Data("2026.9.29".utf8).write(to: copy.appending(path: "Among Us_Data/globalgamemanagers"))
        try Data("x".utf8).write(to: copy.appending(path: "winhttp.dll"))
        try Data("2026.9.29".utf8).write(to: copy.appending(path: ".betterwhisky-game-version"))

        try ModInstaller.refreshCopy(copy, from: game)

        #expect(try String(contentsOf: copy.appending(path: "GameAssembly.dll"), encoding: .utf8) == "new")
        #expect(FileManager.default.fileExists(atPath: copy.appending(path: "winhttp.dll").path))
        #expect(FileManager.default.fileExists(atPath: copy.appending(path: "BepInEx").path))
        #expect(ModInstaller.frozenVersion(copy) == "2026.12.1")
    }
}
