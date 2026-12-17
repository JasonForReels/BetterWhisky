//
//  ModMergedFolderTests.swift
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

struct ModMergedFolderTests {
    private func write(_ text: String, _ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ url: URL) -> String? {
        try? String(contentsOf: url, encoding: .utf8)
    }

    @Test func layersProfileOverSharedGame() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let game = root.appending(path: "game"), overlay = root.appending(path: "profile")
        let merged = root.appending(path: "merged")
        try write("exe", game.appending(path: "Among Us.exe"))
        try write("asm", game.appending(path: "GameAssembly.dll"))
        try write("assets", game.appending(path: "Among Us_Data/data.assets"))
        try write("cfg", game.appending(path: "Among Us_Data/boot.config"))
        try write("doorstop", overlay.appending(path: "winhttp.dll"))
        try write("plugin", overlay.appending(path: "BepInEx/plugins/Mod.dll"))
        try write("mine", overlay.appending(path: "Among Us_Data/boot.config"))

        let result = try ModMergedFolder.build(game: game, overlay: overlay, into: merged)

        #expect(read(merged.appending(path: "Among Us.exe")) == "exe")
        #expect(read(merged.appending(path: "Among Us_Data/data.assets")) == "assets")
        #expect(read(merged.appending(path: "Among Us_Data/boot.config")) == "mine")
        #expect(read(merged.appending(path: "winhttp.dll")) == "doorstop")
        #expect(read(merged.appending(path: "BepInEx/plugins/Mod.dll")) == "plugin")
        #expect(result.linked == 3)
        #expect(result.fromProfile == 3)

        // Hard links share storage with the install; the overlay stays untouched.
        let inGame = try FileManager.default.attributesOfItem(atPath: merged.appending(path: "GameAssembly.dll").path)
        let inMerged = try FileManager.default.attributesOfItem(atPath: game.appending(path: "GameAssembly.dll").path)
        #expect(inGame[.systemFileNumber] as? UInt64 == inMerged[.systemFileNumber] as? UInt64)
        #expect(read(overlay.appending(path: "Among Us_Data/boot.config")) == "mine")
    }

    @Test func rebuildPicksUpGameUpdates() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let game = root.appending(path: "game"), overlay = root.appending(path: "profile")
        let merged = root.appending(path: "merged")
        try write("v1", game.appending(path: "GameAssembly.dll"))
        try write("p", overlay.appending(path: "BepInEx/a.dll"))
        try ModMergedFolder.build(game: game, overlay: overlay, into: merged)
        try FileManager.default.removeItem(at: game.appending(path: "GameAssembly.dll"))
        try write("v2", game.appending(path: "GameAssembly.dll"))
        try ModMergedFolder.build(game: game, overlay: overlay, into: merged)
        #expect(read(merged.appending(path: "GameAssembly.dll")) == "v2")
        #expect(read(merged.appending(path: "BepInEx/a.dll")) == "p")
    }
}

struct ModSharedProfileTests {
    private func write(_ text: String, _ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ url: URL) -> String? { try? String(contentsOf: url, encoding: .utf8) }

    @Test func convertsKeepsModsAndFollowsGameUpdates() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let game = root.appending(path: "Among Us")
        let copy = root.appending(path: "Among Us Mods/TOU/game")
        try write("asm1", game.appending(path: "GameAssembly.dll"))
        try write("data", game.appending(path: "Among Us_Data/a.assets"))
        try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: game, to: copy)
        try write("door", copy.appending(path: "winhttp.dll"))
        try write("plug", copy.appending(path: "BepInEx/plugins/M.dll"))

        try ModSharedProfile.enable(copy, game: game)
        #expect(ModSharedProfile.isShared(copy))
        #expect(read(copy.appending(path: "winhttp.dll")) == "door")
        #expect(read(copy.appending(path: "BepInEx/plugins/M.dll")) == "plug")
        #expect(read(copy.appending(path: "Among Us_Data/a.assets")) == "data")

        // A mod installed later lands in the game folder; Steam replaces a game file.
        try write("late", copy.appending(path: "BepInEx/plugins/Late.dll"))
        try FileManager.default.removeItem(at: game.appending(path: "GameAssembly.dll"))
        try write("asm2", game.appending(path: "GameAssembly.dll"))
        try ModSharedProfile.refresh(copy, game: game)
        #expect(read(copy.appending(path: "GameAssembly.dll")) == "asm2")
        #expect(read(copy.appending(path: "BepInEx/plugins/Late.dll")) == "late")
        #expect(read(copy.appending(path: "BepInEx/plugins/M.dll")) == "plug")

        try ModSharedProfile.disable(copy, game: game)
        #expect(!ModSharedProfile.isShared(copy))
        #expect(read(copy.appending(path: "GameAssembly.dll")) == "asm2")
        #expect(read(copy.appending(path: "winhttp.dll")) == "door")
        #expect(ModSharedProfile.linkCount(copy.appending(path: "GameAssembly.dll")) == 1)
    }
}
