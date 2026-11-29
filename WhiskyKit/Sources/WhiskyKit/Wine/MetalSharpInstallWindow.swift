//
//  MetalSharpInstallWindow.swift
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

/// A small window with the download's progress bar.
@MainActor
final class InstallProgressWindow {
    private let panel: NSPanel
    private let bar = NSProgressIndicator()
    private var observation: NSKeyValueObservation?

    init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 90),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        panel.title = "Installing MetalSharp Wine"
        let label = NSTextField(labelWithString: "Downloading and checking MetalSharp Wine…")
        label.frame = NSRect(x: 20, y: 52, width: 320, height: 18)
        bar.frame = NSRect(x: 20, y: 22, width: 320, height: 20)
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = 1
        panel.contentView?.addSubview(label)
        panel.contentView?.addSubview(bar)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    func track(_ progress: Progress) {
        observation = progress.observe(\.fractionCompleted) { [weak self] progress, _ in
            let value = progress.fractionCompleted
            Task { @MainActor in self?.bar.doubleValue = value }
        }
    }

    func close() {
        observation = nil
        panel.close()
    }
}

struct ForeignPrefixError: LocalizedError {
    var errorDescription: String? {
        "This bottle was made with the Intel runtime. It was left unchanged: create a new bottle."
    }
}
