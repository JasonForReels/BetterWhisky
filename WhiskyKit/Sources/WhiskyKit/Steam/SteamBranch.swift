//
//  SteamBranch.swift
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

/// Which Steam branch (beta) a game follows, so a game that updated past
/// what its mods support can go back one version.
///
/// Some games, Among Us among them, keep a `public-previous` branch: the
/// previous live version, served by Steam itself. Switching to it is what
/// Steam's Properties > Betas does: the game's manifest records the branch
/// under `UserConfig` > `BetaKey`, and the client downloads that build the
/// next time it reads the manifest. No console, no other tool, no sign-in
/// beyond the one Steam already has.
public enum SteamBranch {
    /// Steam's name for the previous live version.
    public static let previous = "public-previous"

    /// The branch the game follows, or nil for the default (`public`).
    public static func current(appId: Int, bottleURL: URL) -> String? {
        guard let url = manifestURL(appId: appId, bottleURL: bottleURL),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return betaKey(in: text)
    }

    /// Moves the game to `branch` (nil for the default) and has Steam fetch it.
    ///
    /// The client rewrites manifests while it runs, so it is closed for the
    /// edit and started again, hidden, afterwards; it then downloads the build.
    @MainActor
    public static func switchTo(_ branch: String?, appId: Int, bottle: Bottle) async throws {
        guard let steamRoot = SteamLibrary.detectInstall(bottleURL: bottle.url) else {
            throw SteamLaunchError.steamNotInstalled
        }
        guard let url = manifestURL(appId: appId, bottleURL: bottle.url) else {
            throw SteamLaunchError.gameNotFound(appId: appId)
        }
        try await Wine.prepareBottlePrefix(bottle: bottle)
        _ = try await SteamInstallService.shutDownClient(steamRoot: steamRoot, bottle: bottle)
        let text = try String(contentsOf: url, encoding: .utf8)
        try settingBetaKey(branch, in: text).write(to: url, atomically: true, encoding: .utf8)
        SteamLauncher.startClient(steamExe: steamRoot.appending(path: "steam.exe"), bottle: bottle)
    }

    /// The build Steam has installed for the game, if it says.
    public static func installedBuild(appId: Int, bottleURL: URL) -> Int? {
        manifestURL(appId: appId, bottleURL: bottleURL).flatMap { SteamAppManifest(contentsOf: $0) }?.buildID
    }

    /// Waits until Steam has finished installing a build other than
    /// `oldBuild`, reporting the download's progress as it goes.
    ///
    /// - Returns: Whether it finished before `timeout`.
    @MainActor
    public static func waitForNewBuild(
        appId: Int, bottleURL: URL, oldBuild: Int?, timeout: Duration = .seconds(45 * 60),
        progress: @MainActor (Double?) -> Void = { _ in }
    ) async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while ContinuousClock.now < deadline {
            if let url = manifestURL(appId: appId, bottleURL: bottleURL),
               let manifest = SteamAppManifest(contentsOf: url) {
                if isDone(manifest, oldBuild: oldBuild) { return true }
                progress(manifest.downloadFraction)
            }
            try? await Task.sleep(for: .seconds(3))
            if Task.isCancelled { return false }
        }
        return false
    }

    static func isDone(_ manifest: SteamAppManifest, oldBuild: Int?) -> Bool {
        manifest.isFullyInstalled && manifest.stateFlags & 2 == 0 && manifest.buildID != oldBuild
    }

    static func manifestURL(appId: Int, bottleURL: URL) -> URL? {
        guard let steamRoot = SteamLibrary.detectInstall(bottleURL: bottleURL),
              let library = SteamInstallService.libraryHolding(appId: appId, steamRoot: steamRoot, bottleURL: bottleURL)
        else { return nil }
        return library.appending(path: "steamapps/appmanifest_\(appId).acf")
    }

    // MARK: Manifest text

    static func betaKey(in text: String) -> String? {
        guard let block = userConfigRange(in: text) else { return nil }
        let pattern = #""BetaKey"\s*"([^"]*)""#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(block, in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        let key = String(text[range])
        return key.isEmpty || key == "public" ? nil : key
    }

    /// The manifest with `UserConfig` > `BetaKey` set to `branch` (removed
    /// for nil) and the game marked as needing an update, so the client
    /// fetches the branch's build as soon as it starts.
    static func settingBetaKey(_ branch: String?, in text: String) -> String {
        var text = text
        let keyPattern = #"\n[ \t]*"BetaKey"[ \t]*"[^"]*""#
        if let block = userConfigRange(in: text) {
            let inner = String(text[block])
                .replacingOccurrences(of: keyPattern, with: "", options: [.regularExpression, .caseInsensitive])
            text.replaceSubrange(block, with: inner)
            if let branch, let block = userConfigRange(in: text), let open = text[block].firstIndex(of: "{") {
                text.insert(contentsOf: "\n\t\t\"BetaKey\"\t\t\"\(branch)\"", at: text.index(after: open))
            }
        } else if let branch, let close = text.lastIndex(of: "}") {
            text.insert(contentsOf: "\t\"UserConfig\"\n\t{\n\t\t\"BetaKey\"\t\t\"\(branch)\"\n\t}\n", at: close)
        }
        return markingUpdateRequired(text)
    }

    /// Sets bit 2 (update required) on `StateFlags`.
    static func markingUpdateRequired(_ text: String) -> String {
        let pattern = #"("StateFlags"\s*")(\d+)(")"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 2), in: text),
              let flags = Int(text[range]) else { return text }
        var text = text
        text.replaceSubrange(range, with: String(flags | 2))
        return text
    }

    /// The `{ … }` of the top-level `UserConfig` block, braces included.
    static func userConfigRange(in text: String) -> Range<String.Index>? {
        guard let name = text.range(of: "\"UserConfig\""),
              let open = text[name.upperBound...].firstIndex(of: "{"),
              let close = text[open...].firstIndex(of: "}") else { return nil }
        return open..<text.index(after: close)
    }
}
