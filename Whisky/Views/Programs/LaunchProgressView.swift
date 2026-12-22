//
//  LaunchProgressView.swift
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

import SwiftUI
import WhiskyKit

/// What a launch screen needs to know about the game that's starting.
struct LaunchRequest: Identifiable {
    let id = UUID()
    let title: String
    let modName: String?
    let artworkURL: URL?
    let monitor: ModLaunchMonitor
    let steamWasRunning: Bool
    /// The mod's first start in this profile: BepInEx builds its game files
    /// first, which takes a few minutes once.
    var firstStart = false
}

/// Shown while a Steam game starts. Each step is ticked off from the log that
/// step writes, so a slow start shows where it is rather than a spinner.
struct LaunchProgressView: View {
    let request: LaunchRequest
    var onClose: () -> Void

    @State private var progress = LaunchProgress(stage: .steam)
    @State private var artwork: NSImage?
    @State private var now = Date()

    private struct Step: Identifiable {
        let id: LaunchProgress.Stage
        let title: String
        var detail: String?
    }

    private var steps: [Step] {
        var steps = [
            Step(id: .steam, title: request.steamWasRunning ? "Steam is running" : "Starting Steam"),
            Step(id: .launch, title: "Steam is starting \(request.title)")
        ]
        if let modName = request.modName {
            let plugins = progress.stage == .mod && progress.pluginsTotal > 0
                ? "\(progress.pluginsLoaded) of \(progress.pluginsTotal) plugins" : nil
            let detail = request.firstStart && progress.stage <= .mod
                ? [plugins, "First start: getting the game ready for the mod. This takes a few minutes, once."]
                    .compactMap { $0 }.joined(separator: " · ")
                : plugins
            // A mod with its own loading screen takes over from here, so this
            // step only says the game is on its way, not that it's ready.
            let title = hasOwnSplash ? "Loading game: its loading screen opens next" : "Loading \(modName)"
            steps.append(Step(id: .mod, title: title, detail: detail))
        }
        steps.append(Step(id: .window, title: "Opening the game"))
        return steps
    }

    /// Whether the mod brings its own loading screen (Town of Us: Mira does).
    private var hasOwnSplash: Bool {
        request.modName != nil && ModSplashScreen.isShipped(in: request.monitor.gameFolder)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            VStack(alignment: .leading, spacing: 12) {
                ForEach(steps) { step in
                    stepRow(step)
                }
            }
            .padding(.horizontal, 4)
            if request.firstStart {
                Text("If the game stops on a Privacy Policy screen, quit it and press Play again: "
                    + "BetterWhisky signs the mod in with your account before the next start.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Text(elapsed)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.tertiary)
                Spacer()
                Button(progress.stage == .done ? "Done" : "Hide", action: onClose)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 420)
        .task { await watch() }
        .onAppear {
            // Runs on its own, so the game still comes forward after this screen closes.
            ModSplashScreen.bringGameForwardWhenOpen(title: request.title, afterSplash: hasOwnSplash)
        }
        .task { await loadArtwork() }
    }

    /// The one bright element: the game's own art, with its name and the mod on it.
    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            if let artwork {
                Color.clear
                    .overlay { Image(nsImage: artwork).resizable().scaledToFill() }
                    .clipped()
            } else {
                Rectangle().fill(.quaternary)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Text(request.title).font(.title3.weight(.semibold))
                if let modName = request.modName {
                    HStack(spacing: 6) {
                        Circle().fill(.green).frame(width: 6, height: 6)
                        Text(modName)
                    }
                    .font(.callout)
                }
            }
            .foregroundStyle(.white)
            .padding(16)
        }
        .frame(height: 132)
        .overlay(alignment: .topTrailing) {
            // Closes this screen only; the game keeps starting.
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(.black.opacity(0.45), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Close")
            .accessibilityLabel("Close")
            .padding(10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func stepRow(_ step: Step) -> some View {
        let state: Int = progress.stage > step.id ? 1 : (progress.stage == step.id ? 0 : -1)
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Group {
                switch state {
                case 1: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case 0: ProgressView().controlSize(.small)
                default: Image(systemName: "circle").foregroundStyle(.quaternary)
                }
            }
            .frame(width: 16, height: 16)
            Text(step.title)
                .foregroundStyle(state < 0 ? .tertiary : (state == 0 ? .primary : .secondary))
            Spacer()
            if let detail = step.detail {
                Text(detail)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 20)
    }

    private var elapsed: String {
        let seconds = Int(now.timeIntervalSince(request.monitor.startedAt))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func watch() async {
        while !Task.isCancelled {
            let monitor = request.monitor
            let wasRunning = request.steamWasRunning
            let latest = await Task.detached { monitor.progress(steamWasRunning: wasRunning) }.value
            withAnimation(.easeOut(duration: 0.2)) { progress = latest }
            now = Date()
            // Some mods (Town of Us: Mira) bring their own loading screen. Once
            // it's up, it shows the progress: bring it forward and step aside.
            if hasOwnSplash, let splash = await ModSplashScreen.runningPID() {
                onClose()
                ModSplashScreen.bringForward(splash)
                minimizeBetterWhisky()
                return
            }
            if latest.stage == .done {
                // BepInEx writes the game's interop on the first start, so that's
                // when the mod can first be pre-compiled for the next one.
                let folder = request.monitor.gameFolder
                if request.modName != nil, ModPrecompiler.isNeeded(folder) {
                    Task.detached(priority: .utility) { try? await ModPrecompiler.run(folder) }
                }
                try? await Task.sleep(for: .seconds(2))
                onClose()
                minimizeBetterWhisky()
                return
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// The game is open: BetterWhisky gets out of its way, to the Dock.
    private func minimizeBetterWhisky() {
        Task { @MainActor in
            // Let the sheet finish closing first; a window can't minimize with one open.
            try? await Task.sleep(for: .milliseconds(400))
            for window in NSApp.windows where window.isVisible && window.canBecomeMain {
                window.miniaturize(nil)
            }
        }
    }

    private func loadArtwork() async {
        guard let url = request.artworkURL else { return }
        artwork = await IconCache.shared.sampledArtwork(for: url)?.image
    }
}

/// A game's mod settings: which mod is on, installing and removing mods, and
/// options that apply to every modded start.
struct ModPickerSheet: View {
    @ObservedObject var program: Program
    @Environment(\.dismiss) private var dismiss
    @State private var expanded = true
    @State private var modsChanged = 0
    @AppStorage(SteamModLauncher.reduceMemoryKey) private var reduceMemory = true
    @AppStorage(SteamModLauncher.shareInstallKey) private var shareInstall = false

    private var title: String {
        program.name.replacingOccurrences(of: ".exe", with: "", options: [.caseInsensitive, .backwards])
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Profile Options") {
                    Toggle(isOn: $shareInstall) {
                        Text("One game install for all profiles (experimental)")
                        Text("Each profile keeps only its own mods, like BepInEx, not a full game copy. Saves space.")
                    }
                    Toggle(isOn: $reduceMemory) {
                        Text("Reduce memory use")
                        Text("Keeps the mod's .NET memory smaller. Turn off if a mod misbehaves.")
                    }
                }
                ModsSectionView(program: program, isExpanded: $expanded, modsChanged: $modsChanged)
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .navigationTitle("Mods for \(title)")
        .frame(width: 520, height: 560)
        .onChange(of: shareInstall) {
            let game = program.url.deletingLastPathComponent()
            let share = shareInstall
            Task.detached {
                for profile in ModInstaller.installedModFolders(forGame: game) {
                    if share {
                        try? ModSharedProfile.enable(profile.folder, game: game)
                    } else {
                        try? ModSharedProfile.disable(profile.folder, game: game)
                    }
                }
            }
        }
        .onChange(of: reduceMemory) {
            // The launcher script carries the setting, so rewrite it now.
            SteamModLauncher.refreshScripts(bottleURL: program.bottle.url)
        }
    }
}

/// A mod's own loading screen, such as the BepInEx splash that Town of Us: Mira
/// ships ("Among Us is loading"), which runs as its own Wine process.
enum ModSplashScreen {
    static let executableName = "ThetaHalo.BepInExSplash.exe"

    /// Whether a mod profile ships the splash screen. A profile that shares the
    /// game install keeps BepInEx under `game` (and its own files under `overlay`).
    static func isShipped(in profile: URL) -> Bool {
        ["", "game", "overlay"].contains { sub in
            let patchers = (sub.isEmpty ? profile : profile.appending(path: sub)).appending(path: "BepInEx/patchers")
            let path = patchers.path(percentEncoded: false)
            let folders = (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
            return folders.contains { folder in
                let exe = patchers.appending(path: folder).appending(path: executableName)
                return FileManager.default.fileExists(atPath: exe.path(percentEncoded: false))
            }
        }
    }

    /// The process running `executable` (the splash screen by default), if
    /// any. Wine shows a program's Windows path as its command, so this
    /// matches the first `.exe` in it: a script that only names the game
    /// further along its command line isn't the game.
    static func runningPID(executable: String = executableName) async -> pid_t? {
        await Task.detached {
            let process = Process()
            process.executableURL = URL(filePath: "/bin/ps")
            process.arguments = ["-Ao", "pid=,command="]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let lines = (String(bytes: data, encoding: .utf8) ?? "").split(separator: "\n")
            let name = executable.lowercased()
            guard let line = lines.first(where: { line in
                let command = line.lowercased()
                guard let exe = command.range(of: ".exe") else { return false }
                let program = command[..<exe.upperBound]
                return program.hasSuffix("\\" + name) || program.hasSuffix(" " + name) || program.hasSuffix("/" + name)
            }) else { return nil }
            return pid_t(line.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber })
        }.value
    }

    /// Brings the game to the front the moment its window opens, the way
    /// Windows puts a game it starts in front. A mod's splash screen stays in
    /// front while it's up: the game comes forward once the splash has closed.
    @MainActor
    static func bringGameForwardWhenOpen(title: String, afterSplash: Bool) {
        Task { @MainActor in
            let deadline = Date().addingTimeInterval(600)
            var splashSeen = false
            var windowSince: Date?
            while Date() < deadline {
                try? await Task.sleep(for: .milliseconds(400))
                if afterSplash, await runningPID() != nil {
                    splashSeen = true
                    continue
                }
                guard let game = await runningPID(executable: title + ".exe"), hasWindow(game) else {
                    windowSince = nil
                    continue
                }
                let since = windowSince ?? Date()
                windowSince = since
                // Waits for the splash, unless it hasn't shown up 20 s into the window.
                if afterSplash, !splashSeen, Date().timeIntervalSince(since) < 20 { continue }
                bringForward(game)
                return
            }
        }
    }

    /// Whether the process has a normal window on screen.
    static func hasWindow(_ pid: pid_t) -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { window in
            (window[kCGWindowOwnerPID as String] as? pid_t) == pid
                && (window[kCGWindowLayer as String] as? Int) == 0
        }
    }

    /// Puts a game or its splash screen in front, as Windows does for a game it
    /// starts. macOS ignores a plain activate from an app in the background
    /// (BetterWhisky is minimized by then), so this asks System Events, which
    /// macOS asks the player to allow once. The window can open a moment after
    /// its process, so it tries for a few seconds.
    @MainActor
    static func bringForward(_ pid: pid_t) {
        Task { @MainActor in
            for _ in 0 ..< 8 {
                guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return }
                if NSWorkspace.shared.frontmostApplication?.processIdentifier == pid { return }
                if NSApp.isActive { NSApp.yieldActivation(to: app) }
                app.activate()
                try? await Task.sleep(for: .milliseconds(300))
                if NSWorkspace.shared.frontmostApplication?.processIdentifier != pid {
                    let source = "tell application \"System Events\" to set frontmost of "
                        + "(first process whose unix id is \(pid)) to true"
                    var error: NSDictionary?
                    NSAppleScript(source: source)?.executeAndReturnError(&error)
                }
                try? await Task.sleep(for: .milliseconds(700))
            }
        }
    }
}
