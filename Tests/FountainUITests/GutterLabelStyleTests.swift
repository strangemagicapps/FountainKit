//
//  GutterLabelStyleTests.swift
//  FountainUITests
//
//  The gutter reserves only as much margin as its label style needs.
//

import Testing
@testable import FountainUI

@MainActor
struct GutterLabelStyleTests {

    @Test func gutterWidensWithWhatItDraws() {
        // An icon needs less room than a name, and both need the most.
        let icon = GutterTextView.gutterWidth(for: .icon)
        let text = GutterTextView.gutterWidth(for: .text)
        let both = GutterTextView.gutterWidth(for: .textAndIcon)
        #expect(icon < text)
        #expect(text < both)
    }

    @Test func styleRoundTripsThroughItsRawValue() {
        // Hosts persist the choice by raw value, so each must come back as itself.
        for style in GutterLabelStyle.allCases {
            #expect(GutterLabelStyle(rawValue: style.rawValue) == style)
        }
    }
}
