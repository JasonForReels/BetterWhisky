//
//  ModMergedFolder.swift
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

/// Prototype: builds a profile's game folder from one shared install plus the
/// profile's own mod files, so a profile costs only its mods on disk.
///
/// Every folder in the result is real. Each game file is a hard link to the
/// shared install (Wine and Unity resolve a hard link as an ordinary file, which
/// a symlink does not guarantee), unless the profile has a file at the same
/// path, which wins. Where a hard link isn't possible (another volume) the file
/// is cloned instead. Files the profile adds sit beside the game's.
///
/// Writes the game makes to a hard-linked file would change the shared install,
/// so a launch must treat linked files as read-only; the loader's logs and
/// config live under the profile's own `BepInEx`, which the overlay supplies.
public enum ModMergedFolder {
    /// What a build did, for tests and the UI.
    public struct Result: Equatable {
        public var linked = 0
        public var cloned = 0
        public var fromProfile = 0
    }

    /// Rebuilds `merged` from `game` and `overlay`. Anything already at `merged`
    /// is replaced; `overlay` is never touched.
    @discardableResult
    public static func build(game: URL, overlay: URL, into merged: URL) throws -> Result {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: merged.path(percentEncoded: false)) {
            try fileManager.removeItem(at: merged)
        }
        var result = Result()
        try merge(game: game, overlay: overlay, into: merged, result: &result)
        return result
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }

    private static func names(in folder: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
    }

    private static func merge(game: URL?, overlay: URL?, into merged: URL, result: inout Result) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: merged, withIntermediateDirectories: true)
        let gameNames = game.map(names) ?? []
        let overlayNames = overlay.map(names) ?? []
        for name in Set(gameNames).union(overlayNames).sorted() {
            let fromGame = game.map { $0.appending(path: name) }.flatMap {
                fileManager.fileExists(atPath: $0.path(percentEncoded: false)) ? $0 : nil
            }
            let fromOverlay = overlay.map { $0.appending(path: name) }.flatMap {
                fileManager.fileExists(atPath: $0.path(percentEncoded: false)) ? $0 : nil
            }
            let target = merged.appending(path: name)
            let gameIsFolder = fromGame.map(isDirectory) ?? false
            let overlayIsFolder = fromOverlay.map(isDirectory) ?? false
            if gameIsFolder || overlayIsFolder {
                // A folder on either side is merged, unless the other side has
                // a plain file there: the profile's file then wins.
                if overlayIsFolder || fromOverlay == nil {
                    try merge(game: gameIsFolder ? fromGame : nil, overlay: overlayIsFolder ? fromOverlay : nil,
                              into: target, result: &result)
                } else if let fromOverlay {
                    try fileManager.copyItem(at: fromOverlay, to: target)
                    result.fromProfile += 1
                }
            } else if let fromOverlay {
                try fileManager.copyItem(at: fromOverlay, to: target)
                result.fromProfile += 1
            } else if let fromGame {
                do {
                    try fileManager.linkItem(at: fromGame, to: target)
                    result.linked += 1
                } catch {
                    try fileManager.copyItem(at: fromGame, to: target)
                    result.cloned += 1
                }
            }
        }
    }
}
