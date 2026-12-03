//
//  ModUpdateCenter.swift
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
import WhiskyKit

/// Keeps profile mods up to date, and each profile's copy of the game at the
/// version its mods need.
///
/// Shared by the Library and the program's Mods section, so a mod card and the
/// Mods section show the same state. A profile is a frozen copy of the game
/// with its own mods; updating one of its mods first puts the copy at the game
/// version the new release says it needs: the current game, or the previous
/// one, which Steam serves on its `public-previous` branch.
@MainActor
final class ModUpdateCenter: ObservableObject { // swiftlint:disable:this type_body_length
    static let shared = ModUpdateCenter()

    /// The newest release of each preset mod, by repository.
    @Published private(set) var latest: [String: GitHubRelease] = [:]
    /// What is happening to a profile now, by its copy's folder.
    @Published private(set) var working: [URL: String] = [:]
    /// The outcome of a profile's last update, by its copy's folder.
    @Published private(set) var notes: [URL: String] = [:]

    /// Among Us's public version names, from the wiki; empty until read.
    @Published private(set) var versionNames: [GameVersionNames.Release] = []
    /// Goes up when the main game changes version, so views showing it
    /// read it again.
    @Published private(set) var gameChanges = 0

    /// Reads the version names, at most once a day (the kept copy otherwise).
    func loadVersionNames() async {
        if versionNames.isEmpty { versionNames = await GameVersionNames.releases() }
    }

    /// `19.1.0 (2026.12.1)` when the name is known, else the date version.
    func label(_ dateVersion: String) -> String {
        GameVersionNames.label(for: dateVersion, in: versionNames)
    }

    /// What Steam serves for the game now, as names: the latest and, when
    /// there is one, the previous version. Nil when Steam's cache doesn't say.
    func available(appId: Int, bottle: Bottle, installed: String?) -> String? {
        let branches = SteamAppInfo.branches(appId: appId, bottleURL: bottle.url)
        guard let latest = branches["public"] else { return nil }
        guard let previous = branches[SteamBranch.previous], previous.buildID != latest.buildID else {
            return "Steam has only the latest version."
        }
        let onPrevious = SteamBranch.current(appId: appId, bottleURL: bottle.url) == SteamBranch.previous
        guard let installed, !onPrevious,
              let latestName = GameVersionNames.name(for: installed, in: versionNames),
              let older = GameVersionNames.previous(before: installed, in: versionNames) else {
            return "Steam has the latest version and the one before it."
        }
        return "Steam has \(latestName) and \(older.name)."
    }

    /// Profile updates already tried this run, so a failing one doesn't loop.
    private var tried: Set<String> = []
    /// Repositories whose latest release was checked this run.
    private var checked: Set<String> = []

    // MARK: State

    /// The preset mods in a profile that have a newer, non-test release.
    struct Update {
        let mod: InstalledMod
        let preset: ModPreset
        let release: GitHubRelease
    }

    func updates(for copy: URL) -> [Update] {
        let presets = Self.presets(for: copy)
        return ModInstaller.installedMods(in: copy).compactMap { mod in
            guard let preset = presets.first(where: { $0.repo == mod.repo }),
                  let release = latest[preset.repo], !release.prerelease, release.tagName != mod.version
            else { return nil }
            return Update(mod: mod, preset: preset, release: release)
        }
    }

    /// Whether any of these profiles has an update not tried yet this run.
    func hasUntriedUpdates(_ copies: [URL]) -> Bool {
        copies.contains { copy in
            updates(for: copy).contains { !tried.contains("\(copy.path)|\($0.release.tagName)") }
        }
    }

    static func presets(for copy: URL) -> [ModPreset] {
        guard let exe = ModInstaller.mainExecutable(in: copy) else { return [] }
        return ModPreset.presets(for: exe)
    }

    // MARK: Checking

    /// Reads the latest release of every preset mod in these profiles, once a run.
    func checkReleases(for copies: [URL]) async {
        let repos = Set(copies.flatMap { copy in
            ModInstaller.installedMods(in: copy).map(\.repo)
        }).subtracting(checked)
        for repo in repos {
            checked.insert(repo)
            if let release = try? await GitHubReleases.latestRelease(repo: repo) {
                latest[repo] = release
            }
        }
    }

    /// Checks these profiles and updates every mod that has a newer release.
    func updateAll(copies: [URL], gameFolder: URL, bottle: Bottle) async {
        await loadVersionNames()
        await fetchMissingLogos(copies)
        await checkReleases(for: copies)
        await rematchAfterGameUpdate(copies: copies, gameFolder: gameFolder, bottle: bottle)
        for copy in copies {
            for update in updates(for: copy)
            where tried.insert("\(copy.path)|\(update.release.tagName)").inserted {
                await self.update(update.preset, in: copy, gameFolder: gameFolder, bottle: bottle)
            }
        }
    }

    /// Checks every Steam game's mod profiles in these bottles, at most once
    /// every few hours, and updates what has a newer release. Returns a line
    /// per update made.
    func runIfDue(bottles: [Bottle], defaults: UserDefaults = .standard) async -> [String] {
        let key = "modAutoUpdateLastRun"
        guard Date().timeIntervalSince1970 - defaults.double(forKey: key) > 6 * 60 * 60 else { return [] }
        defaults.set(Date().timeIntervalSince1970, forKey: key)
        var made: [String] = []
        for bottle in bottles {
            for game in SteamLibrary.enumerate(bottleURL: bottle.url) {
                let copies = ModInstaller.installedModFolders(forGame: game.installURL).map(\.folder)
                guard !copies.isEmpty else { continue }
                await updateAll(copies: copies, gameFolder: game.installURL, bottle: bottle)
                made += copies.compactMap { notes[$0] }.filter { $0.hasPrefix("Updated ") }
            }
        }
        return made
    }

    /// Gets the logo of a profile that has none yet (made before logos were
    /// kept for profiles), so its Library tile shows the mod's logo.
    func fetchMissingLogos(_ copies: [URL]) async {
        for copy in copies {
            let folder = copy.deletingLastPathComponent()
            let logo = ModPreset.logoURL(modFolder: folder)
            let repos = Set(ModInstaller.installedMods(in: copy).map(\.repo))
            guard !FileManager.default.fileExists(atPath: logo.path(percentEncoded: false)),
                  let preset = Self.presets(for: copy).first(where: { repos.contains($0.repo) && $0.logoPath != nil })
            else { continue }
            await preset.downloadLogo(into: folder)
        }
    }

    /// After Steam updates the game, moves a profile whose mod is already on
    /// its latest release to the game version that release now needs: a mod
    /// that came out after the game's update supports it, so the profile
    /// goes up with the game. Each game build is looked at once per profile.
    func rematchAfterGameUpdate(copies: [URL], gameFolder: URL, bottle: Bottle) async {
        for copy in copies where working[copy] == nil {
            guard let mod = ModInstaller.installedMods(in: copy).first,
                  let preset = Self.presets(for: copy).first(where: { $0.repo == mod.repo }),
                  let appId = preset.steamAppId,
                  let release = latest[preset.repo], release.tagName == mod.version,
                  let build = SteamAppInfo.branches(appId: appId, bottleURL: bottle.url)["public"]?.buildID,
                  tried.insert("\(copy.path)|game|\(build)").inserted,
                  let required = requiredVersion(for: release, notes: release.body ?? "", appId: appId, bottle: bottle),
                  let have = ModInstaller.frozenVersion(copy) ?? ModGameVersion.installed(gameFolder: copy),
                  !ModGameVersion.matches(required, have),
                  !ModGameVersion.isOlder(required, than: have) else { continue }
            working[copy] = "Moving \(preset.name) to the new Among Us…"
            let result = await matchProfile(
                copy, to: required, modName: preset.name, gameFolder: gameFolder, bottle: bottle, appId: appId
            ) { self.working[copy] = $0 }
            working[copy] = nil
            notes[copy] = result.ok ? "\(preset.name) now runs on Among Us \(label(required))." : result.note
        }
    }

    // MARK: Updating

    /// Updates one preset mod in a profile to its latest release.
    ///
    /// The profile's copy of the game is matched to the release first. A
    /// release the compatibility check has doubts about is left for the Mods
    /// section, which can ask; the note says so.
    func update(_ preset: ModPreset, in copy: URL, gameFolder: URL, bottle: Bottle) async {
        guard working[copy] == nil else { return }
        notes[copy] = nil
        working[copy] = "Checking \(preset.name)…"
        defer { working[copy] = nil }
        do {
            async let readme = GitHubReleases.readme(repo: preset.repo)
            let release = try await GitHubReleases.latestRelease(repo: preset.repo)
            latest[preset.repo] = release
            let readmeText = try? await readme
            let plan = ModReadmePlanner.plan(readme: readmeText, release: release, repo: preset.repo)
            guard let asset = release.assets.first(where: { preset.matchesAsset(named: $0.name) })
                ?? plan?.asset else {
                notes[copy] = "\(preset.name) \(release.tagName) has no file to install."
                return
            }
            let text = [release.body, readmeText].compactMap { $0 }.joined(separator: "\n")
            let required = requiredVersion(for: release, notes: text, appId: preset.steamAppId, bottle: bottle)
            let matched = await matchProfile(
                copy, to: required, modName: preset.name, gameFolder: gameFolder, bottle: bottle,
                appId: preset.steamAppId
            ) { self.working[copy] = $0 }
            guard matched.ok else {
                notes[copy] = matched.note
                return
            }
            var rule = preset.install
            rule.frozenCopy = false
            rule.ownFolder = false
            rule.copyGame = false
            working[copy] = "Downloading \(preset.name) \(release.tagName)…"
            let staged = try await ModInstaller.stage(asset: asset, rule: rule, into: copy)
            defer { ModInstaller.discard(staged) }
            let report = ModCompatibility.check(
                name: preset.name, repo: preset.repo, staged: staged, profile: copy, requiredGameVersion: required
            )
            guard report.worst == .info else {
                notes[copy] = "\(preset.name) \(release.tagName) needs a look before it goes in. "
                    + "Open the mod settings to update it."
                return
            }
            guard let exe = ModInstaller.mainExecutable(in: copy) else { return }
            working[copy] = "Installing \(preset.name) \(release.tagName)…"
            _ = try ModInstaller.installStaged(
                staged, version: release.tagName, name: preset.name, repo: preset.repo, rule: rule,
                gameExecutable: exe, gameFolder: copy, skipping: report.skipped
            )
            notes[copy] = "Updated \(preset.name) to \(release.tagName)."
        } catch {
            notes[copy] = error.localizedDescription
        }
    }

    // MARK: Game versions

    /// The game version a mod release needs: by date against Steam's latest
    /// and previous versions, or what the release says when Steam's cache
    /// doesn't have the dates.
    func requiredVersion(for release: GitHubRelease, notes: String, appId: Int?, bottle: Bottle) -> String? {
        // What the README or notes say, by date version or by public name
        // looked up on the wiki. The devs saying it outright wins.
        if let named = GameVersionNames.statedVersion(in: notes, releases: versionNames) { return named }
        let stated = ModGameVersion.required(in: notes, modVersion: release.tagName)
        if let stated, GameVersionNames.name(for: stated, in: versionNames) != nil { return stated }
        guard let appId else { return stated }
        let branches = SteamAppInfo.branches(appId: appId, bottleURL: bottle.url)
        let latest = branches["public"]
        let previous = branches[SteamBranch.previous].flatMap { $0.buildID == latest?.buildID ? nil : $0 }
        // The wiki's release dates name the actual versions (Steam only says
        // "update"); Steam's own dates are the fallback while the wiki lags.
        if let wiki = GameVersionNames.releaseDates(steamUpdated: latest?.updated, in: versionNames) {
            return ModGameVersion.required(
                published: release.publishedAt, latestLive: wiki.latest, previousLive: wiki.previous, stated: stated
            )
        }
        return ModGameVersion.required(
            published: release.publishedAt, latestLive: latest?.updated, previousLive: previous?.updated,
            stated: stated
        )
    }

    /// Puts a profile's copy of the game at the version a mod release needs.
    ///
    /// Leaves it alone when it is already there or the release doesn't say.
    /// Brings it to the current game when the release supports that, or to
    /// the previous version from Steam when the release needs an older one.
    func matchProfile( // swiftlint:disable:this function_parameter_count
        _ copy: URL, to required: String?, modName: String, gameFolder: URL, bottle: Bottle, appId: Int?,
        status: @MainActor (String) -> Void
    ) async -> (ok: Bool, note: String?) {
        guard let required,
              let have = ModInstaller.frozenVersion(copy) ?? ModGameVersion.installed(gameFolder: copy),
              !ModGameVersion.matches(required, have),
              let game = ModGameVersion.installed(gameFolder: gameFolder) else { return (true, nil) }
        if ModGameVersion.matches(required, game) {
            status("\(modName) now supports Among Us \(game). Updating its copy of the game…")
            do {
                try ModInstaller.refreshCopy(copy, from: gameFolder)
                return (true, nil)
            } catch {
                return (false, error.localizedDescription)
            }
        }
        if ModGameVersion.isOlder(required, than: game), let appId {
            return await fetchPrevious(
                required, modName: modName, gameFolder: gameFolder, bottle: bottle, appId: appId, status: status
            ) { try ModInstaller.refreshCopy(copy, from: gameFolder) }
        }
        return (false, "\(modName) needs Among Us \(required), newer than the \(game) Steam has. "
            + "Let Steam update Among Us; \(modName) updates after that.")
    }

    /// Gets the previous game version from Steam, and if it is `required`,
    /// runs `use` while the game folder holds it. The game then goes back to
    /// the latest version, so playing without mods stays up to date.
    /// Why downloading Steam's previous version wouldn't give `required`, if
    /// it is known beforehand: Steam has no previous version, or the version
    /// names say the previous one is a different version. Nil means go ahead.
    private func previousWontDo(
        _ required: String, modName: String, gameFolder: URL, bottle: Bottle, appId: Int
    ) async -> String? {
        let branches = SteamAppInfo.branches(appId: appId, bottleURL: bottle.url)
        if let latest = branches["public"] {
            guard let previous = branches[SteamBranch.previous], previous.buildID != latest.buildID else {
                return "\(modName) needs Among Us \(label(required)), but Steam has only the latest version. "
                    + "It updates once \(modName) supports the current game."
            }
        }
        await loadVersionNames()
        guard let game = ModGameVersion.installed(gameFolder: gameFolder),
              let older = GameVersionNames.previous(before: game, in: versionNames),
              !GameVersionNames.matches(required, older) else { return nil }
        return "\(modName) needs Among Us \(label(required)). Steam has \(label(game)) and "
            + "\(older.name) (\(older.dateVersion)), so it can't get that version. "
            + "It updates once \(modName) supports the current game."
    }

    func fetchPrevious( // swiftlint:disable:this function_parameter_count
        _ required: String, modName: String, gameFolder: URL, bottle: Bottle, appId: Int,
        status: @MainActor (String) -> Void, use: () throws -> Void
    ) async -> (ok: Bool, note: String?) {
        let wasPrevious = SteamBranch.current(appId: appId, bottleURL: bottle.url) == SteamBranch.previous
        if !wasPrevious, let refusal = await previousWontDo(required, modName: modName, gameFolder: gameFolder,
                                                           bottle: bottle, appId: appId) {
            return (false, refusal)
        }
        status("\(modName) needs Among Us \(label(required)). Getting it from Steam…")
        do {
            if !wasPrevious {
                let oldBuild = SteamBranch.installedBuild(appId: appId, bottleURL: bottle.url)
                try await SteamBranch.switchTo(SteamBranch.previous, appId: appId, bottle: bottle)
                let done = await SteamBranch.waitForNewBuild(
                    appId: appId, bottleURL: bottle.url, oldBuild: oldBuild
                ) { fraction in
                    status("Downloading Among Us \(required) for \(modName)"
                        + (fraction.map { " (\(Int($0 * 100))%)…" } ?? "…"))
                }
                guard done else {
                    return (false, "Steam didn't finish downloading the older Among Us. "
                        + "Check that Steam is signed in, then try \(modName) again.")
                }
            }
            let got = ModGameVersion.installed(gameFolder: gameFolder)
            let matches = got.map { ModGameVersion.matches($0, required) } ?? false
            var note: String?
            if matches {
                status("Making \(modName)'s copy of Among Us \(required)…")
                try use()
            } else {
                note = "\(modName) needs Among Us \(required), but Steam only offers the current version and "
                    + "\(got ?? "the one before it"). It updates once \(modName) supports the current game."
            }
            if !wasPrevious {
                let older = SteamBranch.installedBuild(appId: appId, bottleURL: bottle.url)
                try? await SteamBranch.switchTo(nil, appId: appId, bottle: bottle)
                gameChanges += 1
                Task {
                    _ = await SteamBranch.waitForNewBuild(appId: appId, bottleURL: bottle.url, oldBuild: older)
                    self.gameChanges += 1
                }
            }
            return (matches, note)
        } catch {
            return (false, error.localizedDescription)
        }
    }
}
