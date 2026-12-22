//
//  SteamLibraryModel+Setup.swift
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

import AppKit
import Foundation
import SwiftUI
import WhiskyKit

/// The steps of a one-click Steam setup, in order.
enum SteamSetupStep: Int, CaseIterable, Comparable {
    case creatingBottle
    case installingSteam
    case signingIn
    case loadingLibrary

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var title: String {
        switch self {
        case .creatingBottle: "Create a bottle for Steam"
        case .installingSteam: "Install Steam"
        case .signingIn: "Sign in to Steam"
        case .loadingLibrary: "Load your library"
        }
    }

    /// What to tell the person while this step runs.
    var detail: String {
        switch self {
        case .creatingBottle: "Setting up a Windows environment. This takes a minute."
        case .installingSteam: "Downloading Steam from Valve, installing and updating it."
        case .signingIn: "Steam may update itself first. Then sign in in the Steam window."
        case .loadingLibrary: "Reading the games in your account."
        }
    }
}

extension SteamLibraryModel {
    /// Set by the first-run screen so the Steam Library page starts setup as
    /// it appears: the one click is the button that brought you here.
    static var setupRequested = false

    /// While a setup runs, so nothing else starts another Steam meanwhile.
    static var setupRunning = false

    /// The debug switch in ``setupBottle()``, so the page starts the test run itself.
    static var debugFreshSetupRequested: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "debugSteamSetupFreshBottle")
        #else
        false
        #endif
    }

    /// One click from nothing to a filled Steam Library: makes a bottle,
    /// installs Steam, opens it for sign-in, waits, then brings BetterWhisky
    /// back with the library loaded. Every step that is already done is
    /// skipped, so it is also the way back for a signed-out client.
    func setUpSteam() {
        guard !settingUp else { return }
        setupStep = .creatingBottle
        connection = .loading
        Self.setupRunning = true
        Task {
            defer {
                setupStep = nil
                Self.setupRunning = false
            }
            do {
                let bottle = try await setupBottle()
                setupStep = .signingIn
                if SteamAccount.detectSteamID(bottleURLs: [bottle.url]) == nil {
                    try await openSteamForSignIn(in: bottle)
                    guard await waitForSignIn(in: bottle) else {
                        errorMessage = "Steam wasn't signed in. Choose Set Up Steam to try again."
                        await reload()
                        return
                    }
                    // Signed in, Steam opens its library window: hide it. Not
                    // awaited: Steam can ignore -shutdown under Wine, and setup
                    // must not wait on it.
                    Task { try? await SteamInstallService.hideAfterSignIn(bottle: bottle) }
                }
                setupStep = .loadingLibrary
                await waitForLibraryCache(in: bottle)
                await reload()
                // Back to BetterWhisky, which is already on this page.
                NSApp.activate()
            } catch {
                errorMessage = error.localizedDescription
                await reload()
            }
        }
    }

    private func setupBottle() async throws -> Bottle {
        #if DEBUG
        // For testing the whole flow on a Mac that already has Steam set up:
        // `defaults write com.thejaysmith.BetterWhisky debugSteamSetupFreshBottle -bool YES`
        if UserDefaults.standard.bool(forKey: "debugSteamSetupFreshBottle") {
            UserDefaults.standard.removeObject(forKey: "debugSteamSetupFreshBottle")
            let name = "Steam (Setup Test)"
            var made = bottles.first { $0.settings.name == name }
            if made == nil { made = await BottleVM.shared.createBottleAndWait(named: name) }
            guard let made else {
                throw SteamLaunchError.steamNotInstalled
            }
            setupStep = .installingSteam
            try await SteamClientInstaller.install(into: made)
            return made
        }
        #endif
        return try await provisionBottle { [weak self] status in
            self?.setupStep = status == "Installing Steam…" ? .installingSteam : .creatingBottle
        }
    }

    /// Starts Steam with its window showing, which is where sign-in happens.
    private func openSteamForSignIn(in bottle: Bottle) async throws {
        guard let root = SteamLibrary.detectInstall(bottleURL: bottle.url) else {
            throw SteamLaunchError.steamNotInstalled
        }
        await closeClashingApps(except: bottle)
        try await Wine.prepareBottlePrefix(bottle: bottle)
        setupStep = .installingSteam
        await SteamInstallService.preUpdate(bottle: bottle)
        setupStep = .signingIn
        // Only Steam's sign-in should show: a signed-out client started
        // without `-silent` puts up just that window.
        // Right after it updates itself, Steam often freezes on its first
        // starts under Wine and never shows sign-in. A restart gets past it.
        for _ in 0 ..< 3 {
            let started = Date()
            try await SteamInstallService.showSignIn(bottle: bottle)
            if await waitForSignInWindow(root: root, since: started) { return }
            Wine.killBottle(bottle: bottle)
            try? await Task.sleep(for: .seconds(3))
        }
    }

    /// Steam logs `WaitingForCredentials` once its sign-in window is up.
    private func waitForSignInWindow(root: URL, since: Date) async -> Bool {
        let log = root.appending(path: "logs/steamui_login.txt")
        for _ in 0 ..< 90 { // 3 minutes
            try? await Task.sleep(for: .seconds(2))
            if SteamInstallService.updateFinished(logs: root.appending(path: "logs"), since: since) {
                return false
            }
            let modified = (try? log.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let modified, modified > since,
               let text = try? String(contentsOf: log, encoding: .utf8),
               text.suffix(2000).contains("WaitingForCredentials") {
                return true
            }
        }
        return false
    }

    /// Two Steam clients on one account sign each other out ("Session
    /// Replaced"), so Mac Steam and Wine in other bottles
    /// are closed before this one starts.
    private func closeClashingApps(except bottle: Bottle) async {
        let macSteam = NSRunningApplication.runningApplications(withBundleIdentifier: "com.valvesoftware.steam")
        if !macSteam.isEmpty {
            do {
                macSteam.forEach { $0.terminate() }
                for _ in 0 ..< 20 where macSteam.contains(where: { !$0.isTerminated }) {
                    try? await Task.sleep(for: .milliseconds(500))
                }
                // Mac Steam often ignores a polite quit; make sure it goes.
                macSteam.filter { !$0.isTerminated }.forEach { $0.forceTerminate() }
                try? await Task.sleep(for: .seconds(1))
            }
        }
        for other in BottleVM.shared.bottles where other.url != bottle.url {
            if await Wine.isWineserverRunning(for: other) {
                Wine.killBottle(bottle: other)
                for _ in 0 ..< 10 where await Wine.isWineserverRunning(for: other) {
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
        }
    }

    /// Steam writes `loginusers.vdf` once an account signs in. The first run
    /// updates the client before it shows sign-in, so this waits a long time.
    private func waitForSignIn(in bottle: Bottle) async -> Bool {
        let url = bottle.url
        for _ in 0 ..< 360 { // 30 minutes
            try? await Task.sleep(for: .seconds(5))
            if await Task.detached(operation: { SteamAccount.detectSteamID(bottleURLs: [url]) }).value != nil {
                return true
            }
        }
        return false
    }

    /// The client fills its library cache in the moments after sign-in;
    /// waits until the count stops growing, or about two minutes.
    private func waitForLibraryCache(in bottle: Bottle) async {
        let url = bottle.url
        var last = -1
        for _ in 0 ..< 24 {
            let count = await Task.detached { SteamClientLibrary.ownedAppIDs(bottleURLs: [url]).count }.value
            if count > 0, count == last { return }
            last = count
            try? await Task.sleep(for: .seconds(5))
        }
    }
}

extension SteamLibraryModel {
    /// Applies the game's recommended setup from the game database (its
    /// bottle settings and required components such as `vcrun2019`) and
    /// waits for it. Skipped when the bottle already has that setup and none
    /// of its components are missing, so it is cheap to call before Play.
    func applyRecommendedSetup(appId: Int, bottle: Bottle) async {
        guard let game = SteamLibrary.enumerate(bottleURL: bottle.url).first(where: { $0.appId == appId }),
              let exe = ModInstaller.mainExecutable(in: game.installURL) else { return }
        let program = bottle.programs.first { $0.url == exe } ?? Program(url: exe, bottle: bottle)
        guard let config = GameConfigApplicator.recommendedConfiguration(for: program) else { return }
        let applied = GameConfigSnapshot.load(from: bottle.url)?.appliedEntryId == config.entry.id
        guard !applied || !GameConfigApplicator.missingRecommendedComponents(for: program).isEmpty else { return }

        let coordinator = GameConfigApplyCoordinator.shared
        preparing[appId] = "Installing required components…"
        coordinator.start(
            entry: config.entry, variant: config.variant, bottle: bottle, programURL: exe, installComponents: true
        )
        while coordinator.run(in: bottle) != nil {
            try? await Task.sleep(for: .seconds(2))
        }
        preparing[appId] = nil
        if let toast = coordinator.takeResult(for: config.entry.id, in: bottle), toast.style == .error {
            errorMessage = toast.message
        }
    }
}

/// The one-click setup's checklist: done steps ticked, the current one
/// spinning with a line on what is happening.
struct SteamSetupProgress: View {
    let step: SteamSetupStep

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Setting Up Steam").font(.title2.weight(.semibold))
            ForEach(SteamSetupStep.allCases, id: \.self) { item in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Group {
                        if item < step {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        } else if item == step {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "circle").foregroundStyle(.tertiary)
                        }
                    }
                    .frame(width: 18)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).foregroundStyle(item > step ? .secondary : .primary)
                        if item == step {
                            Text(item.detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: step)
        .frame(width: 360)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Bottle creation for the Steam Library

extension BottleVM {
    /// Creates a bottle and waits for it, for flows that need the bottle next
    /// (the Steam Library making a bottle to install into). Nil if creation
    /// failed; the failure has already been surfaced the usual way.
    func createBottleAndWait(named name: String, winVersion: WinVersion = .win10) async -> Bottle? {
        let location = UserDefaults.standard.url(forKey: "defaultBottleLocation") ?? BottleData.defaultBottleDir
        let request = BottleCreationRequest(
            bottleName: name, winVersion: winVersion, bottleURL: location,
            newBottleDir: location.appending(path: UUID().uuidString)
        )
        await createBottleTask(request: request)
        return bottles.first { $0.url == request.newBottleDir && $0.isAvailable }
    }
}
