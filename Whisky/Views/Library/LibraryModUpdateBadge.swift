//
//  LibraryModUpdateBadge.swift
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

/// The bottom-right corner of a mod card: an update going in, or the offer of
/// one that hasn't. Shown, the card's mods update by themselves.
struct LibraryModUpdateBadge: View {
    /// The profile's copy of the game.
    let copy: URL
    let gameFolder: URL
    let bottle: Bottle?

    @ObservedObject private var updater = ModUpdateCenter.shared

    var body: some View {
        Group {
            if let status = updater.working[copy] {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Updating")
                }
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .cardGlass(.capsule)
                .help(status)
            } else if let update = updater.updates(for: copy).first, let bottle {
                Button {
                    Task { await updater.update(update.preset, in: copy, gameFolder: gameFolder, bottle: bottle) }
                } label: {
                    Label("Update", systemImage: "arrow.down.circle.fill")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .cardGlass(.capsule, interactive: true)
                }
                .buttonStyle(.plain)
                .help(updater.notes[copy] ?? "Update \(update.mod.name) to \(update.release.tagName)")
            }
        }
        .task(id: copy) {
            guard let bottle else { return }
            await updater.updateAll(copies: [copy], gameFolder: gameFolder, bottle: bottle)
        }
    }
}
