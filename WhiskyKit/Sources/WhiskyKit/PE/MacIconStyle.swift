//
//  MacIconStyle.swift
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

/// Gives a Windows program's icon the shape of a Mac app icon.
///
/// Mac icons sit in a rounded square on Apple's icon grid (the shape fills
/// about 80% of the canvas, with a margin for the shadow). A Windows icon that
/// fills its square is clipped to that shape; one drawn on a clear background
/// (a logo, a symbol) is placed on a light tile of that shape, the way Mac
/// apps show such artwork.
public enum MacIconStyle {
    /// The size the styled icon is drawn at, enough for a Retina 128pt icon.
    static let canvas: CGFloat = 256
    /// The rounded square's share of the canvas, and its corner radius as a
    /// share of its side, from Apple's icon grid (824 of 1024, radius 185).
    static let shapeShare: CGFloat = 824.0 / 1_024.0
    static let cornerShare: CGFloat = 185.0 / 824.0
    /// How much of the tile a clear-background icon takes up.
    static let artworkShare: CGFloat = 0.72

    /// The icon drawn in the Mac icon shape.
    public static func styled(_ icon: NSImage) -> NSImage {
        let side = canvas * shapeShare
        let shape = CGRect(x: (canvas - side) / 2, y: (canvas - side) / 2, width: side, height: side)
        let fillsSquare = isOpaqueToCorners(icon)
        return NSImage(size: NSSize(width: canvas, height: canvas), flipped: false) { _ in
            let path = NSBezierPath(roundedRect: shape, xRadius: side * cornerShare, yRadius: side * cornerShare)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
            shadow.shadowBlurRadius = canvas * 0.02
            shadow.shadowOffset = NSSize(width: 0, height: -canvas * 0.01)
            shadow.set()
            NSColor.white.setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()

            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            if fillsSquare {
                icon.draw(in: shape, from: .zero, operation: .sourceOver, fraction: 1)
            } else {
                NSGradient(starting: .white, ending: NSColor(white: 0.88, alpha: 1))?.draw(in: path, angle: -90)
                let art = side * artworkShare
                icon.draw(
                    in: CGRect(x: shape.midX - art / 2, y: shape.midY - art / 2, width: art, height: art),
                    from: .zero, operation: .sourceOver, fraction: 1
                )
            }
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
    }

    /// Whether the icon's artwork reaches all four corners of its square,
    /// so it is a full-bleed picture rather than a shape on a clear background.
    static func isOpaqueToCorners(_ icon: NSImage) -> Bool {
        let size = 32
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return false }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        icon.draw(in: CGRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        // A pixel in from each corner, so a one-pixel rounded edge still counts.
        let points = [(2, 2), (size - 3, 2), (2, size - 3), (size - 3, size - 3)]
        return points.allSatisfy { (bitmap.colorAt(x: $0.0, y: $0.1)?.alphaComponent ?? 0) > 0.9 }
    }
}
