//
//  DisplayChangeWatcher.swift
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
import WhiskyKit

/// Restarts Wine when a monitor is plugged in or unplugged.
///
/// A bottle's wineserver keeps the display layout it started with, so after a
/// display change its windows can draw as a solid colour. A bottle with nothing
/// of yours open is restarted quietly; one with programs open asks first.
@MainActor
final class DisplayChangeWatcher {
    static let shared = DisplayChangeWatcher()

    /// The `UserDefaults` key for the on/off setting. On by default.
    static let enabledKey = "resetWineOnDisplayChange"

    private var observer: NSObjectProtocol?
    private var pending: Task<Void, Never>?
    private var lastLayout: String = DisplayChangeWatcher.currentLayout()

    private init() {}

    func start() {
        guard observer == nil else { return }
        UserDefaults.standard.register(defaults: [Self.enabledKey: true])
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleCheck() }
        }
    }

    /// Waits for the displays to settle: unplugging sends several notifications.
    private func scheduleCheck() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await self?.handleChange()
        }
    }

    private func handleChange() async {
        let layout = Self.currentLayout()
        guard layout != lastLayout else { return }
        lastLayout = layout
        guard UserDefaults.standard.bool(forKey: Self.enabledKey) else { return }

        var busy: [Bottle] = []
        for bottle in BottleVM.shared.bottles where bottle.isAvailable {
            switch await Wine.runState(for: bottle) {
            case .idle:
                break
            case .orphaned:
                await Wine.terminateBottle(bottle)
            case .running:
                busy.append(bottle)
            }
        }
        guard !busy.isEmpty else { return }

        let names = busy.map(\.settings.name).joined(separator: ", ")
        let alert = NSAlert()
        alert.messageText = String(localized: "displayChange.title")
        alert.informativeText = String(localized: "displayChange.message \(names)")
        alert.addButton(withTitle: String(localized: "displayChange.restart"))
        alert.addButton(withTitle: String(localized: "displayChange.notNow"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        for bottle in busy {
            await Wine.terminateBottle(bottle)
        }
    }

    /// Each screen's size, position and scale: what Wine cares about.
    private static func currentLayout() -> String {
        NSScreen.screens
            .map { "\($0.frame.debugDescription)@\($0.backingScaleFactor)" }
            .sorted()
            .joined(separator: "|")
    }
}
