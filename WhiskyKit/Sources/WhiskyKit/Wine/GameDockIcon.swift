//
//  GameDockIcon.swift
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
import ImageIO
import UniformTypeIdentifiers

/// The Dock icon of a game run by the Rosetta-free build: the game's own icon
/// in the shape and margins of a macOS app icon.
enum GameDockIcon {
    /// Hadron's tool that reads the icon out of a Windows executable.
    static let extractor = URL.applicationSupportDirectory
        .appending(path: "Hadron/runtime/dist/bin/hadron-icon")

    /// Writes `game`'s icon to `destination` as an `.icns`.
    static func write(for game: URL, to destination: URL) throws {
        let raw = FileManager.default.temporaryDirectory
            .appending(path: "dock-icon-\(UUID().uuidString).icns")
        defer { try? FileManager.default.removeItem(at: raw) }
        let process = Process()
        process.executableURL = extractor
        process.arguments = [game.path(percentEncoded: false), raw.path(percentEncoded: false)]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0, let source = NSImage(contentsOf: raw),
              let icon = shaped(source) else { return }

        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        guard let output = CGImageDestinationCreateWithURL(
            destination as CFURL, UTType.icns.identifier as CFString, 1, nil
        ) else { return }
        // An .icns holds 1024 pixels only as 512 points at 2x.
        let retina = [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary
        CGImageDestinationAddImage(output, icon, retina)
        CGImageDestinationFinalize(output)
    }

    /// Apple's icon grid: an 824 point rounded square centred in 1024.
    static func shaped(_ image: NSImage) -> CGImage? {
        let size = 1024
        guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(
                  data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        let body = CGRect(x: 100, y: 100, width: 824, height: 824)
        let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -10), blur: 20, color: CGColor(gray: 0, alpha: 0.3))
        context.addPath(shape)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fillPath()
        context.restoreGState()
        context.addPath(shape)
        context.clip()
        context.interpolationQuality = .high
        context.draw(source, in: body)
        return context.makeImage()
    }
}
