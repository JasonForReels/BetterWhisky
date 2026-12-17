//
//  ModSharedProfile.swift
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

/// Experimental: a profile that shares the installed game instead of holding
/// its own copy. The profile keeps its mods in `<Profile>/overlay`; its `game`
/// folder is rebuilt from the installed game plus that overlay before each
/// launch (see ``ModMergedFolder``).
///
/// Mods installed into a shared profile's `game` folder are real files, not
/// links to the game, so each refresh first moves those into the overlay
/// (``absorb(_:game:overlay:skipping:)``) and nothing a mod added is lost.
public enum ModSharedProfile {
    static func overlay(of copy: URL) -> URL {
        copy.deletingLastPathComponent().appending(path: "overlay")
    }

    /// Whether the profile whose game folder is `copy` shares the installed game.
    public static func isShared(_ copy: URL) -> Bool {
        FileManager.default.fileExists(atPath: overlay(of: copy).path(percentEncoded: false))
    }

    /// Turns sharing on for a profile, keeping every file that differs from the game.
    public static func enable(_ copy: URL, game: URL) throws {
        let overlay = overlay(of: copy)
        try FileManager.default.createDirectory(at: overlay, withIntermediateDirectories: true)
        try refresh(copy, game: game)
    }

    /// Turns sharing off: the profile's `game` folder becomes a real copy again.
    public static func disable(_ copy: URL, game: URL) throws {
        let overlay = overlay(of: copy)
        guard isShared(copy) else { return }
        let fileManager = FileManager.default
        try refresh(copy, game: game)
        // Break the links: replace each shared file with its own clone.
        for url in files(in: copy) where linkCount(url) > 1 {
            let temp = url.appendingPathExtension("bw-unlink")
            try fileManager.copyItem(at: url, to: temp)
            try fileManager.removeItem(at: url)
            try fileManager.moveItem(at: temp, to: url)
        }
        try fileManager.removeItem(at: overlay)
    }

    /// Brings a shared profile's `game` folder up to date with the installed game.
    public static func refresh(_ copy: URL, game: URL) throws {
        let overlay = overlay(of: copy)
        let manifest = linksManifest(of: copy)
        let linked = Set(((try? String(contentsOf: manifest, encoding: .utf8)) ?? "")
            .components(separatedBy: "\n"))
        try absorb(copy, game: game, overlay: overlay, skipping: linked)
        try ModMergedFolder.build(game: game, overlay: overlay, into: copy)
        // Remember which files are the game's own, so a game update that swaps
        // one out isn't mistaken for a mod's file next time.
        let names = files(in: copy).filter { linkCount($0) > 1 }.map { relativePath(of: $0, in: copy) }
        try Data(names.sorted().joined(separator: "\n").utf8).write(to: manifest, options: .atomic)
    }

    static func linksManifest(of copy: URL) -> URL {
        copy.deletingLastPathComponent().appending(path: "linked-files.txt")
    }

    /// Moves every file in `merged` that isn't the game's own into `overlay`.
    static func absorb(_ merged: URL, game: URL, overlay: URL, skipping linked: Set<String> = []) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: merged.path(percentEncoded: false)) else { return }
        for url in files(in: merged) {
            let relative = relativePath(of: url, in: merged)
            let original = game.appending(path: relative)
            if linked.contains(relative) || isGameFile(url, original: original) { continue }
            let target = overlay.appending(path: relative)
            try fileManager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: target.path(percentEncoded: false)) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.moveItem(at: url, to: target)
        }
    }

    /// Whether `url` is the game's own file: the same file, or one with the same contents.
    static func isGameFile(_ url: URL, original: URL) -> Bool {
        let fileManager = FileManager.default
        guard let mine = try? fileManager.attributesOfItem(atPath: url.path(percentEncoded: false)),
              let theirs = try? fileManager.attributesOfItem(atPath: original.path(percentEncoded: false))
        else { return false }
        if let mineNumber = mine[.systemFileNumber] as? UInt64, mineNumber == theirs[.systemFileNumber] as? UInt64,
           mine[.systemNumber] as? Int == theirs[.systemNumber] as? Int { return true }
        return mine[.size] as? UInt64 == theirs[.size] as? UInt64
            && fileManager.contentsEqual(atPath: url.path(percentEncoded: false),
                                         andPath: original.path(percentEncoded: false))
    }

    static func linkCount(_ url: URL) -> Int {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        return attributes?[.referenceCount] as? Int ?? 1
    }

    /// The path of `url` inside `folder`, with symlinks (such as /var) resolved on both.
    static func relativePath(of url: URL, in folder: URL) -> String {
        let base = folder.resolvingSymlinksInPath().path(percentEncoded: false)
        let full = url.resolvingSymlinksInPath().path(percentEncoded: false)
        return String(full.dropFirst(base.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    static func files(in folder: URL) -> [URL] {
        guard let walker = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey]
        ) else { return [] }
        return walker.compactMap { $0 as? URL }.filter {
            (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
    }
}
