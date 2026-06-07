//
//  AttributedStringStorageBridge.swift
//  FountainUI
//
//  Bridges a value-type `AttributedString` (produced by ``ScriptFormatter``)
//  into a live `NSTextStorage` backing an `NSTextView`.
//
//  Styling is applied *in place* — only attributes are re-set, the characters
//  are never replaced — so the caret, selection, in-flight IME marked text and
//  the undo stack are left untouched. This is the one unavoidable Cocoa seam:
//  an `NSTextView` is the only host that gives a plain-text-with-derived-styling
//  editor its margins, marked-text handling and scroll/caret control, and it
//  speaks `NSTextStorage`.
//

import AppKit
import Foundation

@MainActor
enum AttributedStringStorageBridge {

    /// Re-style `storage` from a derived `AttributedString` of the *same* text.
    /// The character contents must match; only attributes are reconciled.
    ///
    /// The whole pass is wrapped in one begin/endEditing so layout updates once.
    static func apply(_ attributed: AttributedString, to storage: NSTextStorage) {
        let fullRange = NSRange(location: 0, length: storage.length)
        guard fullRange.length > 0 else { return }

        // Bridge the value type to NSAttributedString, then copy its runs onto
        // the storage. Reading runs off the bridged string keeps this free of
        // any AttributeContainer→dictionary conversion.
        let source = NSAttributedString(attributed)

        // Enforce the precondition: `attributed` must be a styling of the *same*
        // text. Guarding on content (not just length) means a mismatched string
        // skips styling rather than smearing attributes onto the wrong glyphs.
        guard source.string == storage.string else { return }

        storage.beginEditing()
        storage.setAttributes(nil, range: fullRange)
        source.enumerateAttributes(in: NSRange(location: 0, length: source.length)) { attrs, range, _ in
            storage.setAttributes(attrs, range: range)
        }
        storage.endEditing()
    }
}
