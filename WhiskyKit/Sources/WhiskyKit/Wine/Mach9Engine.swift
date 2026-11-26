//
//  Mach9Engine.swift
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

/// Experimental: runs modded games on the Mach9 engine (arm64 Wine and FEX, no
/// Rosetta) in the Rosetta-free build. BepInEx stalls on Hadron but loads here.
///
/// All mods share one prefix of Mach9's own, apart from the bottles. A
/// program opened this way, outside Steam, is not signed in.
public enum Mach9Engine {
    static let root = URL.applicationSupportDirectory
        .appending(path: "com.thejaysmith.BetterWhisky/Mach9")
    static let wineURL = root.appending(path: "engine/wine/bin/wine")
    static let wineserverURL = root.appending(path: "engine/wine/bin/wineserver")

    public static var isInstalled: Bool {
        FileManager.default.isExecutableFile(atPath: wineURL.path(percentEncoded: false))
    }

    /// Whether the setup script has finished, first sign-in included.
    public static var isSetUp: Bool {
        isInstalled && [".first-sign-in", "steam-wrap.sh"].allSatisfy {
            FileManager.default.fileExists(atPath: root.appending(path: $0).path(percentEncoded: false))
        }
    }

    /// Opens the setup script in Terminal, where it shows its progress and
    /// waits while the user signs in to Steam. It runs from a copy outside the
    /// app bundle.
    @MainActor
    public static func openSetup() throws {
        guard let source = Bundle.module.url(forResource: "RosettaFree", withExtension: nil) else {
            throw Mach9Error.noSetup
        }
        let manager = FileManager.default
        let folder = root.appending(path: "setup")
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["setup.command", "mach9-steam-wrap.sh", "launch-option.pl"] {
            let target = folder.appending(path: name)
            try? manager.removeItem(at: target)
            try manager.copyItem(at: source.appending(path: name), to: target)
            try manager.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: target.path(percentEncoded: false)
            )
        }
        guard NSWorkspace.shared.open(folder.appending(path: "setup.command")) else {
            throw Mach9Error.noSetup
        }
    }

    /// Marks a bottle whose prefix this engine made.
    static let prefixMarker = ".mach9-prefix"

    /// Called before this engine's Wine starts in a bottle. Wine upgrades a
    /// prefix another runtime made, in place, which can break it for that
    /// runtime, so only new prefixes and this engine's own are opened.
    static func claimPrefix(for executable: URL, environment: [String: String]?) throws {
        guard executable == wineURL, let path = environment?["WINEPREFIX"] else { return }
        let prefix = URL(filePath: path)
        guard !prefix.path.hasPrefix(root.path) else { return }
        let exists = { (name: String) in
            FileManager.default.fileExists(atPath: prefix.appending(path: name).path(percentEncoded: false))
        }
        if exists(prefixMarker) { return }
        guard !exists("system.reg"), !exists("drive_c") else { throw ForeignPrefixError() }
        try Data().write(to: prefix.appending(path: prefixMarker))
    }

    /// BepInEx's loader is the game folder's `winhttp.dll`. A mod copy can also
    /// hold the old runtime's Direct3D files, which draw nothing on Mach9, so
    /// the engine's own are forced without touching the folder.
    static let overrides = "winhttp=n,b;d3d11,dxgi,d3d10core=b"

    public static func isModded(_ program: URL) -> Bool {
        let loader = program.deletingLastPathComponent().appending(path: "winhttp.dll")
        return FileManager.default.fileExists(atPath: loader.path(percentEncoded: false))
    }

    /// Launches a mod's Steam game through Mac Steam, so it signs in. The game's
    /// launch option runs `mach9-steam-wrap.sh`, installed by the setup as
    /// `steam-wrap.sh` under ``root``, which picks this request up.
    @MainActor
    public static func launchMod(in folder: URL, appID: Int) throws {
        guard FileManager.default.isExecutableFile(atPath: wineURL.path(percentEncoded: false)) else {
            throw Mach9Error.notInstalled
        }
        // Named as the wrapper names the bundle: by the profile's folder.
        let name = folder.deletingLastPathComponent().lastPathComponent
        let icon = root.appending(path: "apps/\(name).app/Contents/Resources/icon.icns")
        try? GameDockIcon.write(for: folder.appending(path: "Among Us.exe"), to: icon)
        let request = "\(appID)\n\(folder.path(percentEncoded: false))\n"
        try request.write(to: root.appending(path: "request.txt"), atomically: true, encoding: .utf8)
        guard let url = URL(string: "steam://rungameid/\(appID)"), NSWorkspace.shared.open(url) else {
            throw Mach9Error.noSteam
        }
    }

    /// Runs a program in `prefix`: a bottle's, or by default the one shared by
    /// Steam mods.
    @MainActor
    static func run(
        at url: URL, args: [String], prefix: URL? = nil,
        onOutput: (@MainActor (ProcessOutput) -> Void)?
    ) async throws -> Wine.ProgramRunResult {
        guard isInstalled else { throw Mach9Error.notInstalled }
        // Windows Steam signs Mac Steam out of the same account, which every
        // Steam launch here needs.
        guard url.lastPathComponent.lowercased() != "steam.exe" else {
            throw Mach9Error.windowsSteam
        }
        let (fileHandle, logFileURL) = try Wine.makeFileHandleWithURL()
        fileHandle.writeApplicationInfo()

        var environment = ProcessInfo.processInfo.environment
        environment["WINEPREFIX"] = (prefix ?? root.appending(path: "prefix")).path(percentEncoded: false)
        if isModded(url) {
            environment["WINEDLLOVERRIDES"] = overrides
        }
        environment["WINEDEBUG"] = "err+all"
        let process = Wine.makeProcess(
            args: [url.path(percentEncoded: false)] + args, environment: environment,
            executableURL: wineURL, directory: url.deletingLastPathComponent()
        )
        let session = ProgramSession(onOutput: onOutput)
        var exitCode: Int32 = 0
        for await output in try process.runStream(
            name: url.lastPathComponent, fileHandle: fileHandle,
            completion: session.pipeCompletion, lateOutput: session.lateOutput
        ) {
            onOutput?(output)
            if case let .terminated(code) = output {
                exitCode = code
            }
        }
        return Wine.ProgramRunResult(
            exitCode: exitCode, logFileURL: logFileURL, runLogEntryId: UUID(),
            outputCompletion: session.finish {}
        )
    }
}

enum Mach9Error: LocalizedError {
    case notInstalled
    case noSteam
    case noSetup
    case windowsSteam

    var errorDescription: String? {
        switch self {
        case .notInstalled: "Run Set Up Rosetta-Free from the BetterWhisky menu first."
        case .noSetup: "The Rosetta-free setup couldn't be opened."
        case .windowsSteam: "The Rosetta-free build doesn't run Windows Steam. Use Steam for Mac."
        case .noSteam: "Steam for Mac couldn't be opened."
        }
    }
}

struct ForeignPrefixError: LocalizedError {
    var errorDescription: String? {
        "This bottle was made with the Intel runtime. It was left unchanged: create a new bottle."
    }
}
