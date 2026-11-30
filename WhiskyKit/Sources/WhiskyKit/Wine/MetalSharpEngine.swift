//
//  MetalSharpEngine.swift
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

/// Experimental: the Rosetta-free build's runtime, MetalSharp Wine
/// (github.com/metalsharp/MetalSharp-Wine): Wine 11 for arm64, with x86 code
/// translated by FEX and Direct3D drawn on Metal by its own graphics lanes.
///
/// Bottles, Windows Steam and mods work as in the normal build. Only the
/// launch differs: the normal build copies DXVK, DXMT or D3DMetal files into the
/// prefix and points DLL overrides at them, all of it x86_64 code for the Intel
/// runtime, so here the engine's own Direct3D is used and picked with
/// `GRAPHICS_BACKEND` instead.
public enum MetalSharpEngine {
    /// The engine inside BetterWhisky (scripts/rosetta-free-release.sh puts it
    /// there, so nothing is downloaded), or else one in Applications.
    static let bundled = Bundle.main.resourceURL?.appending(path: "MetalSharp-Wine.app")
    static let installed = URL(filePath: "/Applications/MetalSharp-Wine.app")
    static let app: URL = {
        if let bundled, FileManager.default.fileExists(atPath: bundled.path(percentEncoded: false)) {
            return bundled
        }
        return installed
    }()
    static let wineURL = app.appending(path: "Contents/MacOS/wine")
    static let wineserverURL = app.appending(path: "Contents/MacOS/wineserver")

    /// The engine release this build installs, and the checksum of its arm64
    /// zip from the release's SHA256SUMS.
    static let releaseVersion = "11.0"
    static let releaseZip = URL(
        string: "https://github.com/metalsharp/MetalSharp-Wine/releases/download/v11.0/MetalSharp-Wine-11.0-arm64.zip"
    )!
    static let releaseSHA256 = "5e826677c423d95484dc03174d68581cba36dac8cfa79ec9f4234503476752b5"
    /// MetalSharp's Developer ID team, which signs and notarizes the app.
    static let teamID = "TQK8H7V7RP"

    /// The folder and name of the `wine` command tools such as winetricks
    /// run: this engine's in the Rosetta-free build, else the Intel runtime's.
    public static var toolBinFolder: URL {
        Rosetta2.isBlocked ? wineURL.deletingLastPathComponent() : WhiskyWineInstaller.binFolder
    }
    public static var toolWineName: String { Rosetta2.isBlocked ? "wine" : "wine64" }

    /// The front of winetricks' `PATH`: ``toolBinFolder``, and in the
    /// Rosetta-free build a stand-in `lipo` before it.
    ///
    /// winetricks asks `lipo` which architecture `wine` is. `lipo` is one of
    /// Apple's developer tools: on a Mac without them it only asks to install
    /// them and answers nothing, so winetricks picks a `wine64` this engine
    /// doesn't have and stops before it downloads anything.
    public static var toolPathPrefix: String {
        let bin = toolBinFolder.path(percentEncoded: false)
        guard Rosetta2.isBlocked, let shims = try? lipoShimFolder() else { return bin }
        return "\(shims.path(percentEncoded: false)):\(bin)"
    }

    /// Environment winetricks needs on top of `WINE`: the 64-bit Wine is
    /// plain `wine` here.
    public static var toolEnvironment: [String: String] {
        Rosetta2.isBlocked ? ["WINE64": "wine"].merging(engineSyncEnvironment) { _, new in new } : [:]
    }

    /// Whether a winetricks verb only installs Microsoft's Visual C++ or
    /// universal C runtime. This engine has those runtimes built in, as
    /// native arm64 for its own programs and x86 for games. The verbs copy
    /// Microsoft's x86 files over them and make every program prefer those,
    /// which stops Wine's own arm64 programs (`start.exe` among them)
    /// starting at all, so the Rosetta-free build never runs them and counts
    /// them as installed.
    public static func isBuiltInRuntimeVerb(_ verb: String) -> Bool {
        guard Rosetta2.isBlocked else { return false }
        let name = verb.lowercased()
        return ["vcrun", "ucrtbase", "msvcp", "vcredist"].contains { name.hasPrefix($0) }
    }

    static let lipoShim = """
        #!/bin/sh
        # BetterWhisky Rosetta-Free: stand-in for lipo, which needs Apple's
        # developer tools. winetricks only runs `lipo -archs FILE`.
        [ "$1" = "-archs" ] && [ -n "$2" ] || exit 1
        case "$(/usr/bin/file -b "$2")" in
            *arm64*) echo arm64 ;;
            *x86_64*) echo x86_64 ;;
            *i386*) echo i386 ;;
            *) exit 1 ;;
        esac

        """

    static func lipoShimFolder() throws -> URL {
        let folder = URL.applicationSupportDirectory
            .appending(path: "com.thejaysmith.BetterWhisky/RosettaFreeTools")
        let lipo = folder.appending(path: "lipo")
        if (try? String(contentsOf: lipo, encoding: .utf8)) != lipoShim {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try lipoShim.write(to: lipo, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: lipo.path(percentEncoded: false)
            )
        }
        return folder
    }

    public static var isInstalled: Bool {
        FileManager.default.isExecutableFile(atPath: wineURL.path(percentEncoded: false))
    }

    /// The installed engine's version, as its app shows it.
    public static var version: String? {
        Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    /// Whether the installed engine is missing or older than ``releaseVersion``.
    public static var needsInstall: Bool {
        guard isInstalled, let version else { return true }
        return version.compare(releaseVersion, options: .numeric) == .orderedAscending
    }

    /// Offers to install or update the engine, then does it with a progress window.
    @MainActor
    public static func offerInstall() {
        let alert = NSAlert()
        let update = isInstalled
        alert.messageText = update
            ? "Update MetalSharp Wine to \(releaseVersion)?" : "Install MetalSharp Wine \(releaseVersion)?"
        alert.informativeText = "The Rosetta-free build runs Windows programs with MetalSharp Wine. "
            + "BetterWhisky downloads it from GitHub (1.4 GB), checks it, and puts MetalSharp-Wine.app "
            + "in Applications."
            + (update ? " Quit any Windows programs first." : "")
        alert.addButton(withTitle: update ? "Update" : "Install")
        alert.addButton(withTitle: "Not Now")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task { @MainActor in
            let window = InstallProgressWindow()
            do {
                try await install(progress: window.track)
                window.close()
                let done = NSAlert()
                done.messageText = "MetalSharp Wine \(releaseVersion) is installed."
                done.runModal()
            } catch {
                window.close()
                NSAlert(error: error).runModal()
            }
        }
    }

    /// Downloads the release, checks its checksum and signature, and replaces
    /// the app in Applications.
    @MainActor
    static func install(progress: (Progress) -> Void) async throws {
        let zip: URL = try await withCheckedThrowingContinuation { continuation in
            let task = URLSession.shared.downloadTask(with: releaseZip) { location, response, error in
                if let error { return continuation.resume(throwing: error) }
                guard let location, (response as? HTTPURLResponse)?.statusCode == 200 else {
                    return continuation.resume(throwing: MetalSharpError.download)
                }
                // The file is removed when this handler returns.
                let kept = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).zip")
                do {
                    try FileManager.default.moveItem(at: location, to: kept)
                    continuation.resume(returning: kept)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            progress(task.progress)
            task.resume()
        }
        let folder = zip.deletingPathExtension()
        defer {
            try? FileManager.default.removeItem(at: zip)
            try? FileManager.default.removeItem(at: folder)
        }
        try await Task.detached {
            guard try sha256(of: zip) == releaseSHA256 else { throw MetalSharpError.checksum }
            try tool("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path])
            let unpacked = folder.appending(path: "MetalSharp-Wine.app")
            try tool("/usr/bin/codesign", [
                "--verify", "--deep", "--strict",
                "-R=anchor apple generic and certificate leaf[subject.OU] = \"\(teamID)\"", unpacked.path
            ], error: .signature)
            let manager = FileManager.default
            if manager.fileExists(atPath: installed.path) {
                _ = try manager.replaceItemAt(installed, withItemAt: unpacked)
            } else {
                try manager.moveItem(at: unpacked, to: installed)
            }
        }.value
    }

    private static func sha256(of url: URL) throws -> String {
        let pipe = Pipe()
        try tool("/usr/bin/shasum", ["-a", "256", url.path], output: pipe)
        let text = String(bytes: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return String(text.prefix(64))
    }

    private static func tool(
        _ path: String, _ args: [String], output: Pipe? = nil, error: MetalSharpError = .unpack
    ) throws {
        let process = Process()
        process.executableURL = URL(filePath: path)
        process.arguments = args
        process.standardOutput = output ?? FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw error }
    }

    /// Marks a bottle whose prefix this engine made.
    static let prefixMarker = ".metalsharp-prefix"

    /// Called before this engine's Wine starts in a bottle. Wine upgrades a
    /// prefix another runtime made, in place, which can break it for that
    /// runtime, so only new prefixes and this engine's own are opened.
    static func claimPrefix(for executable: URL, environment: [String: String]?) throws {
        // Any process given a bottle, not only this engine's own programs: a
        // shell running winetricks starts the engine's wine in it just the same.
        guard let path = environment?["WINEPREFIX"] else { return }
        try claim(URL(filePath: path))
    }

    static func claim(_ prefix: URL) throws {
        let exists = { (name: String) in
            FileManager.default.fileExists(atPath: prefix.appending(path: name).path(percentEncoded: false))
        }
        if exists(prefixMarker) { return }
        // A bottle this engine made before the marker was written has ARM64
        // system files; a main-build bottle has x86-64 ones and is refused.
        let made = exists("system.reg") || exists("drive_c")
        guard !made || hasArm64System(prefix) else { throw ForeignPrefixError() }
        try FileManager.default.createDirectory(at: prefix, withIntermediateDirectories: true)
        try Data().write(to: prefix.appending(path: prefixMarker))
    }

    /// The engine's graphics lane for a bottle's backend. Mullion (`dxmt`) is
    /// its default and draws Direct3D 10 to 12; there is no D3DMetal in the
    /// arm64 engine.
    static func graphicsLane(for backend: GraphicsBackend, switchedByLauncher: Bool = false) -> String {
        // The normal build moves a Steam bottle to DXVK for Chromium; Steam's
        // own web view runs without the GPU here, and the games it starts
        // inherit the lane, so only a DXVK the user picked is kept. MetalSharp
        // runs Among Us on Mullion, and DXVK draws a halo over its players.
        backend == .dxvk && !switchedByLauncher ? "dxvk" : "dxmt"
    }

    /// DLLs the normal build overrides to reach its own graphics files. On this
    /// engine those overrides would turn the engine's Direct3D off.
    static let graphicsDLLs: Set<String> = [
        "d3d8", "d3d9", "d3d10", "d3d10_1", "d3d10core", "d3d11", "d3d12", "d3d12core",
        "dxgi", "ddraw", "nvapi", "nvapi64", "nvngx", "atidxx64"
    ]

    /// `WINEDLLOVERRIDES` without the graphics DLLs; `nil` when nothing is left.
    static func withoutGraphicsOverrides(_ overrides: String) -> String? {
        let entries = overrides.split(separator: ";").compactMap { entry -> String? in
            let parts = entry.split(separator: "=", maxSplits: 1)
            let names = parts[0].split(separator: ",").filter {
                !graphicsDLLs.contains($0.trimmingCharacters(in: .whitespaces).lowercased())
            }
            guard !names.isEmpty else { return nil }
            return names.joined(separator: ",") + (parts.count > 1 ? "=\(parts[1])" : "")
        }
        return entries.isEmpty ? nil : entries.joined(separator: ";")
    }

    /// BepInEx's loader is the game folder's `winhttp.dll`, which only loads
    /// when Wine prefers it to its own.
    static func isModded(_ program: URL) -> Bool {
        let loader = program.deletingLastPathComponent().appending(path: "winhttp.dll")
        return FileManager.default.fileExists(atPath: loader.path(percentEncoded: false))
    }

    /// The environment of a launch: the bottle's own, as the normal build
    /// builds it, with this engine's graphics lane.
    @MainActor
    static func launchEnvironment(
        for url: URL, bottle: Bottle, environment: [String: String]
    ) -> [String: String] {
        var env = Wine.constructWineEnvironment(
            for: bottle, environment: environment, builtinD3D12IsD3DMetal: false
        )
        env.removeValue(forKey: "CX_APPLEGPTK_LIBD3DSHARED_PATH")
        var overrides = env.removeValue(forKey: "WINEDLLOVERRIDES").flatMap(withoutGraphicsOverrides)
        if isModded(url), !(overrides ?? "").contains("winhttp") {
            overrides = [overrides, "winhttp=n,b"].compactMap { $0 }.joined(separator: ";")
        }
        if let overrides {
            env["WINEDLLOVERRIDES"] = overrides
        }
        if env["GRAPHICS_BACKEND"] == nil {
            env["GRAPHICS_BACKEND"] = graphicsLane(
                for: bottle.settings.graphicsBackend, switchedByLauncher: bottle.settings.launcherSwitchedBackend
            )
        }
        return withModRuntime(env, modded: isModded(url))
    }

    /// Lets the BepInEx loader (`winhttp.dll`) of each mod Steam can start load.
    ///
    /// Steam starts a mod through `C:\BetterWhisky\launch-<app>.bat`, so the
    /// mod never gets a launch environment of its own, and the normal build's
    /// per-program registry overrides are skipped on this engine. This writes
    /// the one override a mod needs into the registry, for the mod's
    /// executable name. A game folder without the loader falls back to Wine's.
    @MainActor
    static func allowModLoaders(bottle: Bottle) async {
        let folder = SteamModLauncher.folder(bottle.url)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        for name in names where name.hasPrefix("target-") && name.hasSuffix(".txt") {
            guard let appId = Int(name.dropFirst("target-".count).dropLast(".txt".count)),
                  let target = SteamModLauncher.selected(appId: appId, bottleURL: bottle.url),
                  isModded(target) else { continue }
            let exe = target.lastPathComponent
            let marker = bottle.url.appending(path: ".metalsharp-loader-\(exe)")
            guard !FileManager.default.fileExists(atPath: marker.path(percentEncoded: false)) else { continue }
            do {
                try await Wine.addRegistryKey(
                    bottle: bottle, key: #"HKCU\Software\Wine\AppDefaults\\#(exe)\DllOverrides"#,
                    name: "winhttp", data: "native,builtin", type: .string
                )
                try Data().write(to: marker)
            } catch {
                continue
            }
        }
    }

    /// Prepares a bottle and returns what its launch runs.
    @MainActor
    static func prepareLaunch(
        at url: URL, args: [String], bottle: Bottle, environment: [String: String]
    ) async throws -> Wine.PreparedLaunch {
        guard isInstalled else { throw MetalSharpError.notInstalled }
        try await Wine.prepareBottlePrefix(bottle: bottle)
        await Wine.syncAudioRegistry(bottle: bottle)
        if url.lastPathComponent.lowercased() == "steam.exe" {
            await allowModLoaders(bottle: bottle)
        }
        return Wine.PreparedLaunch(
            environment: launchEnvironment(for: url, bottle: bottle, environment: environment),
            arguments: ["start", "/unix", url.path(percentEncoded: false)] + args
        )
    }
}

enum MetalSharpError: LocalizedError {
    case notInstalled
    case download
    case checksum
    case unpack
    case signature

    var errorDescription: String? {
        switch self {
        case .notInstalled: "Install MetalSharp Wine from the BetterWhisky menu first."
        case .download: "MetalSharp Wine couldn't be downloaded. Check your connection and try again."
        case .checksum: "The MetalSharp Wine download was damaged. Try again."
        case .unpack: "MetalSharp Wine couldn't be unpacked into Applications."
        case .signature: "The MetalSharp Wine download isn't signed by MetalSharp, so it wasn't installed."
        }
    }
}
