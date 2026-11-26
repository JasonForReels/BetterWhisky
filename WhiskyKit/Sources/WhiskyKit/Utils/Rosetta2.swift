//
//  Rosetta2.swift
//  Whisky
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
import os.log

public class Rosetta2 {
    static let rosetta2RuntimeBin = "/Library/Apple/usr/libexec/oah/libRosettaRuntime"

    /// Where ``isRosettaInstalled`` looks for the runtime library. Tests point
    /// it at a temporary file; the app never changes it.
    nonisolated(unsafe) static var runtimePath = rosetta2RuntimeBin

    /// Checked live, not cached at launch: a major macOS update can remove
    /// Rosetta, and a value frozen at launch would keep reporting it missing
    /// (and keep reopening setup) after it is reinstalled.
    public static var isRosettaInstalled: Bool {
        FileManager.default.fileExists(atPath: runtimePath)
    }

    /// Set in a Rosetta-free build (`BW_BLOCK_ROSETTA=YES`): the app never
    /// installs Rosetta and refuses to start Intel-only programs.
    public static let isBlocked =
        (Bundle.main.object(forInfoDictionaryKey: "BWBlockRosetta") as? String) == "YES"

    /// Whether setup has nothing to do about Rosetta.
    public static var isSetupSatisfied: Bool {
        isBlocked || isRosettaInstalled
    }

    /// Whether `url` is a Mach-O program with no arm64 code, which only
    /// Rosetta can run. Scripts and unreadable files are not.
    static func isIntelOnly(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url.resolvingSymlinksInPath()) else { return false }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: 4096), header.count >= 8 else { return false }
        let bytes = [UInt8](header)
        func word(_ offset: Int, bigEndian: Bool) -> UInt32 {
            let slice = bytes[offset ..< offset + 4]
            return (bigEndian ? Array(slice) : slice.reversed()).reduce(0) { $0 << 8 | UInt32($1) }
        }
        let arm64: UInt32 = 0x0100_000C
        if word(0, bigEndian: false) == 0xFEED_FACF {
            return word(4, bigEndian: false) != arm64
        }
        guard word(0, bigEndian: true) == 0xCAFE_BABE else { return false }
        let count = Int(word(4, bigEndian: true))
        // Java class files share the magic number but have a far larger "count".
        guard count > 0, count <= 20, 8 + count * 20 <= bytes.count else { return false }
        return !(0 ..< count).contains { word(8 + $0 * 20, bigEndian: true) == arm64 }
    }

    public static func installRosetta() async throws -> Bool {
        guard !isBlocked else { return false }
        let process = Process()
        let fileHandle = try Wine.makeFileHandle()

        process.executableURL = URL(fileURLWithPath: "/usr/sbin/softwareupdate")
        process.arguments = ["--install-rosetta", "--agree-to-license"]
        fileHandle.writeApplicationInfo()

        let stream = try process.runStream(name: "Install Rosetta 2", fileHandle: fileHandle)
        var status: Int32 = 1
        for await output in stream {
            if case let .terminated(code) = output {
                status = code
            }
        }
        return status == 0
    }
}

/// An Intel-only program was about to start in a Rosetta-free build.
public struct RosettaBlockedError: LocalizedError {
    public let program: String

    public var errorDescription: String? {
        "\(program) needs Rosetta, which this build of BetterWhisky blocks."
    }
}
