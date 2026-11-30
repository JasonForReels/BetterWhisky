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

    func testModdedGamesGetTheModRuntime() {
        let base = ["WINEESYNC": "1", "WINEPREFIX": "/b"]
        let modded = MetalSharpEngine.withModRuntime(base, modded: true)
        XCTAssertNil(modded["WINEESYNC"])
        XCTAssertEqual(modded["FEX_TSOENABLED"], "1")
        XCTAssertEqual(modded["WINEMSYNC"], "0")
        XCTAssertEqual(modded["WINEPREFIX"], "/b")

        let plain = MetalSharpEngine.withModRuntime(base, modded: false)
        XCTAssertNil(plain["WINEESYNC"])
        XCTAssertNil(plain["FEX_TSOENABLED"])
        XCTAssertNil(plain["WINEMSYNC"])
    }
}
