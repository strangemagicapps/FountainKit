//
//  FontCatalog.swift
//  FountainUI
//
//  Discovers the monospaced fonts installed on the system and resolves a
//  stored font selection to a concrete `NSFont`. The user's choice is
//  persisted app-wide (not per document) via the Defaults package.
//

import AppKit
import Defaults

enum FontCatalog {

    /// Display name and sentinel value for the system SF Mono face. SF Mono is
    /// a system font with no stable public family name, so it is represented
    /// by this constant and resolved via `monospacedSystemFont`.
    nonisolated static let systemMono = "SF Mono"

    /// Every monospaced font family available on the system, SF Mono first,
    /// the remainder alphabetised. Computed once per launch.
    @MainActor static let monospacedFamilies: [String] = computeMonospacedFamilies()

    @MainActor private static func computeMonospacedFamilies() -> [String] {
        let manager = NSFontManager.shared
        var families: Set<String> = []
        for family in manager.availableFontFamilies {
            guard let members = manager.availableMembers(ofFontFamily: family),
                  let firstMember = members.first,
                  let postScriptName = firstMember.first as? String,
                  let font = NSFont(name: postScriptName, size: 12)
            else { continue }
            if font.isFixedPitch {
                families.insert(family)
            }
        }
        families.remove(systemMono)
        return [systemMono] + families.sorted()
    }

    /// Resolve a stored selection to a concrete font, falling back to SF Mono
    /// if the named family is unavailable (e.g. a file edited on another Mac).
    @MainActor static func font(named name: String, size: CGFloat) -> NSFont {
        if name == systemMono {
            return .monospacedSystemFont(ofSize: size, weight: .regular)
        }
        if let font = NSFont(name: name, size: size) {
            return font
        }
        if let members = NSFontManager.shared.availableMembers(ofFontFamily: name),
           let firstMember = members.first,
           let postScriptName = firstMember.first as? String,
           let font = NSFont(name: postScriptName, size: size) {
            return font
        }
        return .monospacedSystemFont(ofSize: size, weight: .regular)
    }
}

extension Defaults.Keys {
    /// The monospaced font used by every editor window. Defaults to SF Mono.
    nonisolated static let monospaceFontName = Key<String>("monospaceFontName",
                                                           default: FontCatalog.systemMono)
}
