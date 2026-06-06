//
//  ScriptFormatterTests.swift
//  FountainUITests
//
//  Verifies that ScriptFormatter applies the expected screenplay typography
//  (indents, bold scene headings, inline emphasis) to a text storage.
//

import Testing
import AppKit
@testable import FountainUI

@MainActor
struct ScriptFormatterTests {

    private func formatted(_ text: String,
                           highlightingSurtitled: Bool = false)
        -> (storage: NSTextStorage, fmt: ScriptFormatter) {
        let font = ScriptFormatter.scriptFont(size: 13)
        let fmt = ScriptFormatter(baseFont: font, highlightsSurtitledLines: highlightingSurtitled)
        let storage = NSTextStorage(string: text)
        fmt.applyStyles(to: storage)
        return (storage, fmt)
    }

    /// The resolved opacity of the foreground colour at `index`.
    private func foregroundAlpha(_ storage: NSTextStorage, at index: Int) -> CGFloat? {
        let color = storage.attribute(.foregroundColor, at: index, effectiveRange: nil) as? NSColor
        return color?.usingType(.componentBased)?.alphaComponent
    }

    private func paragraphStyle(_ storage: NSTextStorage, at index: Int) -> NSParagraphStyle? {
        storage.attribute(.paragraphStyle, at: index, effectiveRange: nil) as? NSParagraphStyle
    }

    private func font(_ storage: NSTextStorage, at index: Int) -> NSFont? {
        storage.attribute(.font, at: index, effectiveRange: nil) as? NSFont
    }

    @Test func measuresAPositiveCharacterWidth() {
        let fmt = ScriptFormatter(baseFont: ScriptFormatter.scriptFont(size: 13))
        #expect(fmt.charWidth > 0)
    }

    @Test func characterCueIsIndented() {
        let text = "INT. HOUSE - DAY\n\nMARY\nHello.\n"
        let (storage, fmt) = formatted(text)
        let cueIndex = (text as NSString).range(of: "MARY").location
        let style = paragraphStyle(storage, at: cueIndex)
        #expect(style?.firstLineHeadIndent == 22 * fmt.charWidth)
    }

    @Test func dialogueIsIndented() {
        let text = "INT. HOUSE - DAY\n\nMARY\nHello.\n"
        let (storage, fmt) = formatted(text)
        let dialogueIndex = (text as NSString).range(of: "Hello.").location
        let style = paragraphStyle(storage, at: dialogueIndex)
        #expect(style?.firstLineHeadIndent == 10 * fmt.charWidth)
    }

    @Test func sceneHeadingIsBold() {
        let text = "INT. HOUSE - DAY\n\nAction.\n"
        let (storage, _) = formatted(text)
        let f = font(storage, at: 0)
        #expect(f?.fontDescriptor.symbolicTraits.contains(.bold) == true)
    }

    @Test func actionIsNotBold() {
        let text = "INT. HOUSE - DAY\n\nAction line.\n"
        let (storage, _) = formatted(text)
        let idx = (text as NSString).range(of: "Action line.").location
        let f = font(storage, at: idx)
        #expect(f?.fontDescriptor.symbolicTraits.contains(.bold) == false)
    }

    @Test func transitionIsRightAligned() {
        let text = "Action.\n\nCUT TO:\n\nINT. NEXT - DAY\n"
        let (storage, _) = formatted(text)
        let idx = (text as NSString).range(of: "CUT TO:").location
        #expect(paragraphStyle(storage, at: idx)?.alignment == .right)
    }

    @Test func inlineItalicEmphasisAppliesItalicFont() {
        let text = "INT. HOUSE - DAY\n\nMARY\nIt's a *long* day.\n"
        let (storage, _) = formatted(text)
        // Index of the "l" inside "*long*".
        let idx = (text as NSString).range(of: "long").location
        let f = font(storage, at: idx)
        #expect(f?.fontDescriptor.symbolicTraits.contains(.italic) == true)
    }

    @Test func highlightingDimsNonSurtitledLines() {
        let text = "INT. HOUSE - DAY\n\nA kettle boils.\n\nMARY\nHello there.\n"
        let (storage, _) = formatted(text, highlightingSurtitled: true)

        let action = (text as NSString).range(of: "A kettle boils.").location
        let cue = (text as NSString).range(of: "MARY").location
        // Action and the character cue are not surtitled — both fade.
        #expect(foregroundAlpha(storage, at: action) == 0.3)
        #expect(foregroundAlpha(storage, at: cue) == 0.3)
    }

    @Test func highlightingKeepsSurtitledLinesOpaque() {
        let text = "MARY\nHello there.\n\n~Singing in the rain\n"
        let (storage, _) = formatted(text, highlightingSurtitled: true)

        let dialogue = (text as NSString).range(of: "Hello there.").location
        let lyric = (text as NSString).range(of: "Singing").location
        #expect(foregroundAlpha(storage, at: dialogue) == 1.0)
        #expect(foregroundAlpha(storage, at: lyric) == 1.0)
    }

    @Test func highlightingKeepsDisplayCuesOpaque() {
        // A standalone (THUNDER) is surtitled, so it stays bright while the
        // surrounding action dims.
        let text = "A door creaks.\n\n(THUNDER)\n\nA kettle boils.\n"
        let (storage, _) = formatted(text, highlightingSurtitled: true)

        let cue = (text as NSString).range(of: "(THUNDER)").location
        let action = (text as NSString).range(of: "A kettle boils.").location
        #expect(foregroundAlpha(storage, at: cue) == 1.0)
        #expect(foregroundAlpha(storage, at: action) == 0.3)
    }

    @Test func nothingDimsWhenHighlightDisabled() {
        let text = "INT. HOUSE - DAY\n\nA kettle boils.\n"
        let (storage, _) = formatted(text)
        let action = (text as NSString).range(of: "A kettle boils.").location
        #expect(foregroundAlpha(storage, at: action) == 1.0)
    }

    @Test func everyCharacterIsMonospaced() {
        let text = "INT. HOUSE - DAY\n\nAction with words.\n"
        let (storage, _) = formatted(text)
        var allFixedPitch = true
        storage.enumerateAttribute(.font, in: NSRange(location: 0, length: storage.length)) { value, _, _ in
            if let f = value as? NSFont, !f.fontDescriptor.symbolicTraits.contains(.monoSpace) {
                // Courier reports fixed pitch via the trait; tolerate fonts that
                // don't set it by also accepting equal advance widths.
                let a = ("i" as NSString).size(withAttributes: [.font: f]).width
                let b = ("W" as NSString).size(withAttributes: [.font: f]).width
                if abs(a - b) > 0.01 { allFixedPitch = false }
            }
        }
        #expect(allFixedPitch)
    }
}
