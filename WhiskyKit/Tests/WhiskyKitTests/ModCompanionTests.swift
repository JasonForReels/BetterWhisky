//
//  ModCompanionTests.swift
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

/// BetterCrewLink made to work under Wine: its own title bar, and an overlay
/// that's see-through.
@Suite struct ModCompanionTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "ModCompanion-\(UUID().uuidString)")

    func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    @Test func betterCrewLinkDrawsInSoftwareButKeepsThePlayersChoice() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let companion = try #require(ModCompanion.companions(steamAppId: 945360).first)
        let users = root.appending(path: "drive_c/users")
        let config = users.appending(path: "crossover/AppData/Roaming/bettercrewlink/config.json")
        try FileManager.default.createDirectory(
            at: users.appending(path: "jason/AppData/Roaming"), withIntermediateDirectories: true)
        try write(Data(#"{"enableOverlay":true,"playerConfigMap":{}}"#.utf8), to: config)

        companion.applyDefaultSettings(bottleURL: root)
        for user in ["crossover", "jason"] {
            let file = users.appending(path: "\(user)/AppData/Roaming/bettercrewlink/config.json")
            let settings = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
            #expect(settings["hardware_acceleration"] as? Bool == false)
        }
        var settings = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: config)) as? [String: Any])
        #expect(settings["enableOverlay"] as? Bool == true)
        #expect(settings["playerConfigMap"] != nil)

        try write(Data(#"{"hardware_acceleration":true}"#.utf8), to: config)
        companion.applyDefaultSettings(bottleURL: root)
        settings = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: config)) as? [String: Any])
        #expect(settings["hardware_acceleration"] as? Bool == true)
    }

    @Test func betterCrewLinksWindowsLoseTheirCaptionOnceAndOnlyOnce() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let companion = try #require(ModCompanion.companions(steamAppId: 945360).first)
        let folder = root.appending(path: "drive_c/Program Files/Better-CrewLink")
        try write(Data("exe".utf8), to: folder.appending(path: "Better-CrewLink.exe"))
        let window = "  new BrowserWindow({\n    frame: false,\n    fullscreenable: false,\n  })\n"
        let original = Data(("ASAR" + window + window + "  overlay({ frame: false,\n    transparent: true })").utf8)
        let asar = folder.appending(path: "resources/app.asar")
        try write(original, to: asar)

        companion.applyFilePatches(bottleURL: root)
        let patched = try String(contentsOf: asar, encoding: .utf8)
        #expect(patched.utf8.count == original.count)
        #expect(patched.components(separatedBy: "thickFrame: false,").count == 3)
        #expect(!patched.contains("fullscreenable"))
        #expect(patched.contains("transparent: true"))

        companion.applyFilePatches(bottleURL: root)
        #expect(try String(contentsOf: asar, encoding: .utf8) == patched)
    }
}
