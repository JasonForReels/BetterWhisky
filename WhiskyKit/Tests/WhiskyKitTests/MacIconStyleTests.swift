//
//  MacIconStyleTests.swift
//  WhiskyKitTests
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
import Testing
@testable import WhiskyKit

struct MacIconStyleTests {
    func image(fillingSquare: Bool) -> NSImage {
        NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            NSColor.systemRed.setFill()
            if fillingSquare { rect.fill() } else { NSBezierPath(ovalIn: rect.insetBy(dx: 16, dy: 16)).fill() }
            return true
        }
    }

    @Test func tellsFullBleedIconsFromShapes() {
        #expect(MacIconStyle.isOpaqueToCorners(image(fillingSquare: true)))
        #expect(!MacIconStyle.isOpaqueToCorners(image(fillingSquare: false)))
    }

    @Test func styledIconHasRoundedCornersAndAMargin() {
        let styled = MacIconStyle.styled(image(fillingSquare: true))
        #expect(styled.size == NSSize(width: 256, height: 256))
        // The canvas corners stay clear, as on a Mac icon.
        #expect(!MacIconStyle.isOpaqueToCorners(styled))
    }
}
