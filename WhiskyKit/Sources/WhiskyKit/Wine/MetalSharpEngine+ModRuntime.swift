//
//  MetalSharpEngine+ModRuntime.swift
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

extension MetalSharpEngine {
    /// What a modded game needs from this engine: BepInEx runs the mods on
    /// .NET, whose threads hand data to each other with plain stores.
    ///
    /// FEX runs x86 code without its TSO (x86 memory order) emulation by
    /// default, and MetalSharp's msync can miss a wake-up under that load; on
    /// an M1 either left Town of Us spinning or waiting forever at a different
    /// point each start. FEX reads these only from the environment: its
    /// `Config.json` and `AppConfig` files are not read in this engine.
    public static let modRuntimeEnvironment: KeyValuePairs<String, String> = [
        "FEX_TSOENABLED": "1",
        "FEX_VECTORTSOENABLED": "1",
        "FEX_MEMCPYSETTSOENABLED": "1",
        "FEX_HALFBARRIERTSOENABLED": "0",
        "WINEMSYNC": "0"
    ]

    /// The launch environment with the old engine's sync switch dropped
    /// (MetalSharp's Wine ignores `WINEESYNC`) and, for a modded game, the
    /// settings above.
    static func withModRuntime(_ env: [String: String], modded: Bool) -> [String: String] {
        var env = env
        env.removeValue(forKey: "WINEESYNC")
        if modded {
            for (key, value) in modRuntimeEnvironment {
                env[key] = value
            }
        }
        return env
    }

    /// The guard for launches that don't go through `runStream`, such as
    /// winetricks: throws for a bottle another runtime made. Does nothing
    /// outside the Rosetta-free build.
    public static func claimBottle(at prefix: URL) throws {
        guard Rosetta2.isBlocked else { return }
        try claim(prefix)
    }

    /// Whether `executable` is one of this engine's own programs, compared by
    /// resolved path so `..`, links or another URL base can't slip past the
    /// guard that keeps the engine off main-build bottles.
    static func isEngineProgram(_ executable: URL, engine: URL = app) -> Bool {
        let root = engine.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
        let path = executable.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
        let folder = root.hasSuffix("/") ? root : root + "/"
        return path.hasPrefix(folder)
    }

    /// Whether the prefix's `system32\ntdll.dll` is an ARM64 PE (machine
    /// 0xAA64), as in this engine's prefixes; the main build's are x86-64.
    static func hasArm64System(_ prefix: URL) -> Bool {
        let ntdll = prefix.appending(path: "drive_c/windows/system32/ntdll.dll")
        guard let handle = try? FileHandle(forReadingFrom: ntdll) else { return false }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 4096), head.count >= 0x40 else { return false }
        let peOffset = head[0x3C..<0x40].enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
        guard peOffset + 6 <= head.count,
              head[peOffset..<peOffset + 4].elementsEqual([0x50, 0x45, 0, 0]) else { return false }
        return head[peOffset + 4] == 0x64 && head[peOffset + 5] == 0xAA
    }

    /// `set` lines for Steam's launch script, so a mod Steam starts gets the
    /// same settings as one BetterWhisky starts itself.
    public static func modRuntimeScriptLines(onlyIf condition: String) -> [String] {
        guard Rosetta2.isBlocked else { return [] }
        return modRuntimeEnvironment.map { key, value in
            #"if exist "\#(condition)" set "\#(key)=\#(value)""#
        }
    }
}
