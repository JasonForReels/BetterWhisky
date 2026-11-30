//
//  MetalSharpEngineTests.swift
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

@testable import WhiskyKit
import XCTest

final class MetalSharpEngineTests: XCTestCase {
    func testGraphicsOverridesAreDropped() {
        XCTAssertEqual(
            MetalSharpEngine.withoutGraphicsOverrides("dxgi,d3d11,winhttp=n,b;d3d12=b;mscoree=n"),
            "winhttp=n,b;mscoree=n"
        )
        XCTAssertNil(MetalSharpEngine.withoutGraphicsOverrides("dxgi,d3d11,d3d10core=n,b"))
    }

    func testGraphicsLane() {
        XCTAssertEqual(MetalSharpEngine.graphicsLane(for: .dxvk), "dxvk")
        XCTAssertEqual(MetalSharpEngine.graphicsLane(for: .recommended), "dxmt")
        XCTAssertEqual(MetalSharpEngine.graphicsLane(for: .d3dMetal), "dxmt")
        // DXVK the Steam launcher rule chose, not the user, goes to Mullion.
        XCTAssertEqual(MetalSharpEngine.graphicsLane(for: .dxvk, switchedByLauncher: true), "dxmt")
    }

    func testEngineProgramsAreFoundHoweverSpelled() {
        let engine = URL(filePath: "/Applications/X.app/Contents/Resources/MetalSharp-Wine.app")
        let spellings = [
            "/Applications/X.app/Contents/Resources/MetalSharp-Wine.app/Contents/MacOS/wine",
            "/Applications/X.app/Contents/Resources/MetalSharp-Wine.app/Contents/lib/wine/../../bin/wineserver",
            "/Applications/X.app/Contents/Resources/./MetalSharp-Wine.app/Contents/bin/wine"
        ]
        for path in spellings {
            XCTAssertTrue(MetalSharpEngine.isEngineProgram(URL(filePath: path), engine: engine), path)
        }
        let others = [
            "/Users/u/Library/Application Support/com.thejaysmith.BetterWhisky/Libraries/Wine/bin/wine64",
            "/Applications/X.app/Contents/Resources/MetalSharp-Wine.appx/wine"
        ]
        for path in others {
            XCTAssertFalse(MetalSharpEngine.isEngineProgram(URL(filePath: path), engine: engine), path)
        }
    }

    func testArm64SystemTellsOurBottlesFromMainOnes() throws {
        func prefix(machine: [UInt8]) throws -> URL {
            let root = FileManager.default.temporaryDirectory.appending(path: "PE-\(UUID().uuidString)")
            let dir = root.appending(path: "drive_c/windows/system32")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var header = [UInt8](repeating: 0, count: 0x100)
            header[0] = 0x4D; header[1] = 0x5A; header[0x3C] = 0x80
            header.replaceSubrange(0x80..<0x86, with: [0x50, 0x45, 0, 0] + machine)
            try Data(header).write(to: dir.appending(path: "ntdll.dll"))
            return root
        }
        let arm = try prefix(machine: [0x64, 0xAA])
        let intel = try prefix(machine: [0x64, 0x86])
        defer {
            try? FileManager.default.removeItem(at: arm)
            try? FileManager.default.removeItem(at: intel)
        }
        XCTAssertTrue(MetalSharpEngine.hasArm64System(arm))
        XCTAssertFalse(MetalSharpEngine.hasArm64System(intel))
        XCTAssertFalse(MetalSharpEngine.hasArm64System(URL(filePath: "/nonexistent")))
    }

    func testOnlyNewAndOwnBottlesAreClaimed() throws {
        func bottle(machine: [UInt8]?) throws -> URL {
            let root = FileManager.default.temporaryDirectory.appending(path: "Claim-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            guard let machine else { return root }
            let dir = root.appending(path: "drive_c/windows/system32")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var header = [UInt8](repeating: 0, count: 0x100)
            header[0x3C] = 0x80
            header.replaceSubrange(0x80..<0x86, with: [0x50, 0x45, 0, 0] + machine)
            try Data(header).write(to: dir.appending(path: "ntdll.dll"))
            try Data("WINE REGISTRY Version 2\n".utf8).write(to: root.appending(path: "system.reg"))
            return root
        }
        let fresh = try bottle(machine: nil)
        let own = try bottle(machine: [0x64, 0xAA])
        let intel = try bottle(machine: [0x64, 0x86])
        defer { [fresh, own, intel].forEach { try? FileManager.default.removeItem(at: $0) } }
        let marker = MetalSharpEngine.prefixMarker

        XCTAssertNoThrow(try MetalSharpEngine.claim(fresh))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fresh.appending(path: marker).path))
        XCTAssertNoThrow(try MetalSharpEngine.claim(own))
        XCTAssertTrue(FileManager.default.fileExists(atPath: own.appending(path: marker).path))
        XCTAssertThrowsError(try MetalSharpEngine.claim(intel))
        XCTAssertFalse(FileManager.default.fileExists(atPath: intel.appending(path: marker).path))

        // A shell running winetricks is guarded like the engine's own wine.
        XCTAssertThrowsError(try MetalSharpEngine.claimPrefix(
            for: URL(filePath: "/usr/bin/env"), environment: ["WINEPREFIX": intel.path]
        ))
    }

    func testModdedGamesGetTheModRuntime() {
        let base = ["WINEESYNC": "1", "WINEPREFIX": "/b"]
        let modded = MetalSharpEngine.withModRuntime(base, modded: true)
        XCTAssertNil(modded["WINEESYNC"])
        XCTAssertEqual(modded["FEX_TSOENABLED"], "1")
        XCTAssertEqual(modded["WINEMSYNC"], "0")
        XCTAssertEqual(modded["FEX_STRICTINPROCESSSPLITLOCKS"], "1")
        XCTAssertEqual(modded["DOTNET_gcConcurrent"], "0")
        XCTAssertEqual(modded["WINEPREFIX"], "/b")

        // Every process agrees on msync with the wineserver, plain games too.
        let plain = MetalSharpEngine.withModRuntime(["WINEMSYNC": "1", "WINEESYNC": "1"], modded: false)
        XCTAssertNil(plain["WINEESYNC"])
        XCTAssertNil(plain["FEX_TSOENABLED"])
        XCTAssertEqual(plain["WINEMSYNC"], "0")
    }

    func testSplashScreenIsTurnedOff() throws {
        let game = FileManager.default.temporaryDirectory.appending(path: "Splash-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: game) }
        let patcher = game.appending(path: "BepInEx/patchers/BepInEx.SplashScreen")
        try FileManager.default.createDirectory(at: patcher, withIntermediateDirectories: true)
        let config = game.appending(path: "BepInEx/config/BepInEx.SplashScreen.cfg")

        MetalSharpEngine.turnOffSplashScreen(gameFolder: game)
        XCTAssertTrue(try String(contentsOf: config, encoding: .utf8).contains("Enabled = false"))

        try Data("[General]\nEnabled = true\nOnlyNoConsole = true\n".utf8).write(to: config)
        MetalSharpEngine.turnOffSplashScreen(gameFolder: game)
        let text = try String(contentsOf: config, encoding: .utf8)
        XCTAssertTrue(text.contains("Enabled = false"))
        XCTAssertTrue(text.contains("OnlyNoConsole = true"))
    }
}
