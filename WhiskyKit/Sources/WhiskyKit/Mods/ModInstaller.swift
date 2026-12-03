//
//  ModInstaller.swift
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
import os.log

/// A mod BetterWhisky put into a game folder, recorded so it can be updated or removed.
public struct InstalledMod: Codable, Hashable, Sendable, Identifiable {
    public var id: String { repo }
    public var name: String
    public var repo: String
    public var version: String
    public var installedAt: Date
    /// Files written, relative to the game folder.
    public var files: [String]
}

public enum ModInstallError: LocalizedError {
    case unsafePath(String)
    case extractFailed(String)
    case unsupportedFile(String)

    public var errorDescription: String? {
        switch self {
        case .unsafePath(let path): return "The archive has a file outside the game folder: \(path)"
        case .extractFailed(let message): return "Couldn't unzip the mod: \(message)"
        case .unsupportedFile(let name): return "\(name) isn't a .zip, a .dll or a folder."
        }
    }
}

/// The result of an install: where the mod went and which executable to launch.
public struct ModInstallResult: Sendable {
    public var gameFolder: URL
    public var executable: URL
    public var mod: InstalledMod
}

/// Downloads, unpacks and installs mods into a game folder.
public enum ModInstaller {
    static let manifestName = ".betterwhisky-mods.json"
    static let backupFolder = ".betterwhisky-backup"
    private static let logger = Logger(subsystem: Bundle.whiskyBundleIdentifier, category: "ModInstaller")

    // MARK: Entry points

    /// Installs a mod from a GitHub release asset.
    public static func install( // swiftlint:disable:this function_parameter_count
        asset: GitHubRelease.Asset, version: String, name: String, repo: String,
        rule: ModInstallRule, gameExecutable: URL, profile: String? = nil, session: URLSession = .shared
    ) async throws -> ModInstallResult {
        let work = try makeWorkFolder()
        defer { try? FileManager.default.removeItem(at: work) }
        let (downloaded, _) = try await session.download(from: asset.browserDownloadURL)
        let file = work.appending(path: asset.name)
        try FileManager.default.moveItem(at: downloaded, to: file)
        return try await installFile(
            file, version: version, name: name, repo: repo, rule: rule,
            gameExecutable: gameExecutable, profile: profile
        )
    }

    /// Installs a local `.zip`, `.dll` or mod folder the user dropped onto the game.
    public static func installLocal(
        file: URL, rule: ModInstallRule? = nil, gameExecutable: URL
    ) async throws -> ModInstallResult {
        let ext = file.pathExtension.lowercased()
        guard isLocalModSource(file) else { throw ModInstallError.unsupportedFile(file.lastPathComponent) }
        let rule = rule ?? ModInstallRule(
            mode: ext == "dll" ? .copyFile : .extract,
            subpath: ext == "dll" && hasBepInEx(gameExecutable.deletingLastPathComponent()) ? "BepInEx/plugins" : ""
        )
        let name = file.deletingPathExtension().lastPathComponent
        return try await installFile(
            file, version: "local", name: name, repo: "local/\(name)", rule: rule, gameExecutable: gameExecutable,
            keepExisting: true
        )
    }

    /// Mods recorded in a game folder.
    public static func installedMods(in gameFolder: URL) -> [InstalledMod] {
        guard let data = try? Data(contentsOf: gameFolder.appending(path: manifestName)) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([InstalledMod].self, from: data)) ?? []
    }

    /// Removes a mod's files and puts back any game files it replaced.
    public static func uninstall(_ mod: InstalledMod, from gameFolder: URL) throws {
        let fileManager = FileManager.default
        let backup = gameFolder.appending(path: backupFolder).appending(path: safeName(mod.repo))
        // Config files are the player's settings, kept for a reinstall or update.
        for relative in mod.files where !relative.lowercased().hasPrefix("bepinex/config/") {
            let target = try resolve(relative, in: gameFolder)
            try? fileManager.removeItem(at: target)
            try? fileManager.removeItem(at: try resolve("\(disabledFolder)/\(relative)", in: gameFolder))
            let saved = backup.appending(path: relative)
            if fileManager.fileExists(atPath: saved.path(percentEncoded: false)) {
                try makeParent(of: target)
                try fileManager.moveItem(at: saved, to: target)
            }
        }
        try? fileManager.removeItem(at: backup)
        try writeManifest(installedMods(in: gameFolder).filter { $0.repo != mod.repo }, to: gameFolder)
    }

    /// Whether the folder's BepInEx plugins already hold `<name>.dll`, as when
    /// a mod's download bundles a library its README lists as a dependency.
    public static func bundles(plugin name: String, in folder: URL) -> Bool {
        let plugins = folder.appending(path: "BepInEx/plugins")
        guard let walker = FileManager.default.enumerator(at: plugins, includingPropertiesForKeys: nil) else {
            return false
        }
        let wanted = name.lowercased() + ".dll"
        return walker.contains { ($0 as? URL)?.lastPathComponent.lowercased() == wanted }
    }

    public static func hasBepInEx(_ gameFolder: URL) -> Bool {
        FileManager.default.fileExists(atPath: gameFolder.appending(path: "BepInEx").path(percentEncoded: false))
    }

    // MARK: Install steps

    // swiftlint:disable:next function_parameter_count
    static func installFile(
        _ file: URL, version: String, name: String, repo: String,
        rule: ModInstallRule, gameExecutable: URL, profile: String? = nil, keepExisting: Bool = false
    ) async throws -> ModInstallResult {
        let gameFolder = try targetFolder(rule: rule, name: name, gameExecutable: gameExecutable, profile: profile)
        let staged = try await stage(file, rule: rule, gameFolder: gameFolder)
        defer { discard(staged) }
        return try installStaged(
            staged, version: version, name: name, repo: repo, rule: rule,
            gameExecutable: gameExecutable, gameFolder: gameFolder, keepExisting: keepExisting
        )
    }

    /// Where a mod with its own folder lives: `<Game> Mods/<Mod>` next to the game.
    public static func modFolder(for modName: String, game gameFolder: URL) -> URL {
        gameFolder.deletingLastPathComponent()
            .appending(path: "\(gameFolder.lastPathComponent) Mods")
            .appending(path: safeName(modName))
    }

    /// Mods installed in their own folders for the game at `gameFolder`, by name.
    public static func installedModFolders(forGame gameFolder: URL) -> [(folder: URL, name: String)] {
        let root = gameFolder.deletingLastPathComponent().appending(path: "\(gameFolder.lastPathComponent) Mods")
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        )) ?? []
        return folders.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { folder in
            let copy = folder.appending(path: "game")
            if let mod = installedMods(in: copy).first { return (copy, mod.name) }
            // A profile with no mods yet is still a profile.
            if FileManager.default.fileExists(atPath: copy.path(percentEncoded: false)) {
                return (copy, folder.lastPathComponent)
            }
            return installedMods(in: folder).first.map { (folder, $0.name) }
        }
    }

    /// Copies the game to a sibling folder named after the mod, unless that copy exists already.
    static func copyGameFolder(_ gameFolder: URL, for modName: String) throws -> URL {
        let copy = gameFolder.deletingLastPathComponent()
            .appending(path: "\(gameFolder.lastPathComponent) - \(safeName(modName))")
        if !FileManager.default.fileExists(atPath: copy.path(percentEncoded: false)) {
            try FileManager.default.copyItem(at: gameFolder, to: copy)
            // Mods recorded in the original belong to the original.
            try? FileManager.default.removeItem(at: copy.appending(path: manifestName))
            try? FileManager.default.removeItem(at: copy.appending(path: backupFolder))
        }
        return copy
    }

    /// Whether `url` is something a local install takes: a `.zip`, a `.dll` or a folder.
    public static func isLocalModSource(_ url: URL) -> Bool {
        isFolder(url) || ["zip", "dll"].contains(url.pathExtension.lowercased())
    }

    static func isFolder(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }

    static func extract(_ zip: URL, into folder: URL, stripTopFolder: Bool) async throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if isFolder(zip) {
            // A mod folder: copied whole, then unwrapped like a zip's top folder,
            // so its contents land in the game unless it's a folder the game uses.
            try FileManager.default.copyItem(at: zip, to: folder.appending(path: zip.lastPathComponent))
            // Twice: the folder itself, then a version folder inside it.
            return unwrap(unwrap(folder))
        }
        try await run("/usr/bin/ditto", [
            "-x", "-k", zip.path(percentEncoded: false), folder.path(percentEncoded: false)
        ])
        try? FileManager.default.removeItem(at: folder.appending(path: "__MACOSX"))

        guard stripTopFolder else { return folder }
        return unwrap(folder)
    }

    /// The single wrapper folder inside `folder`, or `folder` itself.
    static func unwrap(_ folder: URL) -> URL {
        let entries = ((try? FileManager.default
            .contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])) ?? [])
            .filter { !$0.lastPathComponent.hasPrefix(".") }
        // Only strip a wrapper folder, never a folder the game itself uses.
        if entries.count == 1, let only = entries.first,
           (try? only.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
           !["bepinex", "plugins", "dotnet", "mods"].contains(only.lastPathComponent.lowercased()) {
            return only
        }
        return folder
    }

    /// Copies every file under `source` into `target`, backing up game files it replaces.
    /// Returns the written paths relative to the game folder.
    static func merge(_ source: URL, into target: URL, gameFolder: URL, backupKey: String) throws -> [String] {
        let fileManager = FileManager.default
        let sourceRoot = source.standardizedFileURL.resolvingSymlinksInPath().path
        let gameRoot = gameFolder.standardizedFileURL.path
        let backup = gameFolder.appending(path: backupFolder).appending(path: backupKey)
        var written: [String] = []

        guard let walker = fileManager.enumerator(
            at: source, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]
        ) else { return [] }
        for case let item as URL in walker {
            let values = try item.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            if values.isSymbolicLink == true { throw ModInstallError.unsafePath(item.lastPathComponent) }
            guard values.isRegularFile == true else { continue }
            let itemPath = item.standardizedFileURL.resolvingSymlinksInPath().path
            guard itemPath.hasPrefix(sourceRoot + "/") else { throw ModInstallError.unsafePath(itemPath) }
            let relativeToSource = String(itemPath.dropFirst(sourceRoot.count + 1))

            let destination = target.appending(path: relativeToSource).standardizedFileURL
            guard destination.path.hasPrefix(gameRoot + "/") else { throw ModInstallError.unsafePath(relativeToSource) }
            let relativeToGame = String(destination.path.dropFirst(gameRoot.count + 1))

            // A config file already in the profile holds the player's settings: keep it.
            if relativeToGame.lowercased().hasPrefix("bepinex/config/"),
               fileManager.fileExists(atPath: destination.path) {
                continue
            }
            try makeParent(of: destination)
            if fileManager.fileExists(atPath: destination.path) {
                let saved = backup.appending(path: relativeToGame)
                try makeParent(of: saved)
                try? fileManager.removeItem(at: saved)
                try fileManager.moveItem(at: destination, to: saved)
            }
            try fileManager.copyItem(at: item, to: destination)
            written.append(relativeToGame)
        }
        return written
    }

    // MARK: Helpers

    static func makeParent(of url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    static func resolve(_ relative: String, in folder: URL) throws -> URL {
        let root = folder.standardizedFileURL
        let url = relative.isEmpty ? root : root.appending(path: relative).standardizedFileURL
        guard url.path == root.path || url.path.hasPrefix(root.path + "/") else {
            throw ModInstallError.unsafePath(relative)
        }
        return url
    }

    public static func safeName(_ text: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_."))
        return String(text.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
    }

    static func writeManifest(_ mods: [InstalledMod], to gameFolder: URL) throws {
        let url = gameFolder.appending(path: manifestName)
        guard !mods.isEmpty else { try? FileManager.default.removeItem(at: url); return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(mods).write(to: url, options: .atomic)
    }

    static func makeWorkFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "BetterWhiskyMods-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func run(_ tool: String, _ arguments: [String]) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let errors = Pipe()
        process.standardError = errors
        process.standardOutput = FileHandle.nullDevice
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { finished in
                if finished.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    let data = errors.fileHandleForReading.readDataToEndOfFile()
                    let message = String(data: data, encoding: .utf8) ?? "exit \(finished.terminationStatus)"
                    continuation.resume(throwing: ModInstallError.extractFailed(message))
                }
            }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }
}

// MARK: - Frozen copies

public extension ModInstaller {
    /// The mod's frozen copy of the game: `<Game> Mods/<Mod>/game`, cloned from
    /// the installed game when it doesn't exist yet. On APFS the clone shares
    /// storage with the original until Steam changes it.
    public static func frozenCopy(of gameFolder: URL, for modName: String) throws -> URL {
        let copy = modFolder(for: modName, game: gameFolder).appending(path: "game")
        if !FileManager.default.fileExists(atPath: copy.path(percentEncoded: false)) {
            try FileManager.default.createDirectory(
                at: copy.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try FileManager.default.copyItem(at: gameFolder, to: copy)
            for leftover in [manifestName, backupFolder, ".betterwhisky-loader"] {
                try? FileManager.default.removeItem(at: copy.appending(path: leftover))
            }
            if let version = ModGameVersion.installed(gameFolder: copy) {
                try? Data(version.utf8).write(to: copy.appending(path: ".betterwhisky-game-version"))
            }
        }
        return copy
    }

    /// The game's own executable in `folder`: a top-level .exe that isn't a
    /// crash reporter or uninstaller.
    public static func mainExecutable(in folder: URL, preferring name: String? = nil) -> URL? {
        if let name {
            let url = folder.appending(path: name)
            if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) { return url }
        }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return names.filter { $0.lowercased().hasSuffix(".exe") }
            .filter { name in !["crash", "unins", "redist", "setup"].contains { name.lowercased().contains($0) } }
            .sorted()
            .first
            .map { folder.appending(path: $0) }
    }

    /// Brings a profile's copy of the game to the game in `gameFolder`, keeping
    /// its mods.
    ///
    /// Each of the game's own files and folders replaces the copy's, so the
    /// copy's mod loader, plugins and other files of its own stay; the mod
    /// loader rebuilds its cache for the new game files on the next start.
    /// Then records the copy's new game version.
    public static func refreshCopy(_ copy: URL, from gameFolder: URL) throws {
        let fileManager = FileManager.default
        let skip: Set<String> = [manifestName, backupFolder, ".betterwhisky-loader", ".betterwhisky-game-version"]
        for name in try fileManager.contentsOfDirectory(atPath: gameFolder.path(percentEncoded: false))
        where !skip.contains(name) {
            let target = copy.appending(path: name)
            if fileManager.fileExists(atPath: target.path(percentEncoded: false)) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.copyItem(at: gameFolder.appending(path: name), to: target)
        }
        let marker = copy.appending(path: ".betterwhisky-game-version")
        if let version = ModGameVersion.installed(gameFolder: copy) {
            try Data(version.utf8).write(to: marker)
        } else {
            try? fileManager.removeItem(at: marker)
        }
    }

    /// The game version a frozen copy was made at.
    public static func frozenVersion(_ copy: URL) -> String? {
        (try? Data(contentsOf: copy.appending(path: ".betterwhisky-game-version")))
            .flatMap { String(data: $0, encoding: .utf8) }
    }

}
