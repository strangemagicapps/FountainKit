//
//  FontCatalogTests.swift
//  FountainUITests
//
//  Verifies monospace font discovery and resolution, plus the Defaults key.
//

import Testing
import AppKit
import Defaults
@testable import FountainUI

@MainActor
struct FontCatalogTests {

    @Test func sfMonoIsTheFirstAndDefaultChoice() {
        #expect(FontCatalog.monospacedFamilies.first == FontCatalog.systemMono)
        #expect(Defaults.Keys.monospaceFontName.defaultValue == FontCatalog.systemMono)
    }

    @Test func discoversSeveralMonospaceFamiliesWithoutDuplicates() {
        let families = FontCatalog.monospacedFamilies
        #expect(families.count > 1)
        #expect(Set(families).count == families.count)
    }

    @Test func everyListedFamilyResolvesToAFixedPitchFont() {
        for family in FontCatalog.monospacedFamilies {
            let font = FontCatalog.font(named: family, size: 13)
            #expect(font.isFixedPitch, "\(family) should resolve to a fixed-pitch font")
        }
    }

    @Test func systemMonoResolvesToTheSystemMonospacedFont() {
        let font = FontCatalog.font(named: FontCatalog.systemMono, size: 13)
        #expect(font.pointSize == 13)
        #expect(font.isFixedPitch)
    }

    @Test func unknownFamilyFallsBackToSystemMono() {
        let font = FontCatalog.font(named: "Definitely Not A Real Font 9000", size: 13)
        #expect(font.isFixedPitch)
        #expect(font.pointSize == 13)
    }
}
