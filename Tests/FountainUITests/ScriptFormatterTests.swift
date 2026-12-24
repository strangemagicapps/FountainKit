//
//  ScriptFormatterTests.swift
//  FountainUITests
//
//  Verifies that ScriptFormatter builds the expected screenplay typography
//  (indents, bold scene headings, inline emphasis, dimming) into a value-type
//  `AttributedString`. Assertions read the AppKit attribute scope directly off
//  the runs — no live text storage required.
//

import Testing
import AppKit
@testable import FountainUI

@MainActor
struct ScriptFormatterTests {

    private func formatted(_ text: String,
                           layout: ScriptLayout = .screenplay,
                           highlightingSurtitled: Bool = false)
        -> (attr: AttributedString, fmt: ScriptFormatter) {
        let font = ScriptFormatter.scriptFont(size: 13)
        let fmt = ScriptFormatter(baseFont: font, layout: layout,
                                  highlightsSurtitledLines: highlightingSurtitled)
        return (fmt.attributedString(for: text), fmt)
    }

    /// The `AttributedString.Index` at the start of `needle` within `text`.
    private func index(of needle: String, in text: String,
                       _ attr: AttributedString) -> AttributedString.Index {
        let nsRange = (text as NSString).range(of: needle)
        return Range(nsRange, in: attr)!.lowerBound
    }

    /// The attribute container of the run containing `idx`.
    private func attributes(_ attr: AttributedString,
                            at idx: AttributedString.Index) -> AttributeContainer? {
        attr[idx..<attr.endIndex].runs.first?.attributes
    }

    /// `container`'s AppKit attributes as a `[Key: Any]` dictionary.
    ///
    /// `NSFont` and `NSParagraphStyle` are not `Sendable`, so the typed
    /// `.appKit.font` / `.appKit.paragraphStyle` accessors warn under Swift 6.
    /// Read through the dictionary, as `ScriptFormatter` does, to avoid that.
    private func appKitAttributes(_ container: AttributeContainer) -> [NSAttributedString.Key: Any] {
        (try? Dictionary(container, including: \.appKit)) ?? [:]
    }

    private func paragraphStyle(_ attr: AttributedString,
                                at idx: AttributedString.Index) -> NSParagraphStyle? {
        attributes(attr, at: idx).flatMap { appKitAttributes($0)[.paragraphStyle] as? NSParagraphStyle }
    }

    private func font(_ attr: AttributedString,
                      at idx: AttributedString.Index) -> NSFont? {
        attributes(attr, at: idx).flatMap { appKitAttributes($0)[.font] as? NSFont }
    }

    /// The resolved opacity of the foreground colour at `idx`.
    private func foregroundAlpha(_ attr: AttributedString,
                                 at idx: AttributedString.Index) -> CGFloat? {
        let color = attributes(attr, at: idx)?.appKit.foregroundColor
        return color?.usingType(.componentBased)?.alphaComponent
    }

    @Test func measuresAPositiveCharacterWidth() {
        let fmt = ScriptFormatter(baseFont: ScriptFormatter.scriptFont(size: 13))
        #expect(fmt.charWidth > 0)
    }

    @Test func characterWidthIsOneColumn() {
        // The screenplay margins are counted in columns, so the width of `0`
        // must be the advance of every ASCII letter too. Checked for every
        // family the font picker offers, without typesetting any text.
        // (Not `maximumAdvancement`: Monaco has wider non-ASCII glyphs.)
        func advance(of character: Character, in font: NSFont) -> CGFloat {
            var unit = UniChar(character.utf16.first!)
            var glyph: CGGlyph = 0
            guard CTFontGetGlyphsForCharacters(font as CTFont, &unit, &glyph, 1) else { return 0 }
            return font.advancement(forCGGlyph: glyph).width
        }
        for family in FontCatalog.monospacedFamilies {
            let font = FontCatalog.font(named: family, size: 13)
            let width = ScriptFormatter.measureCharWidth(font)
            #expect(width > 0, "\(family)")
            for character: Character in ["M", "i", "W"] {
                #expect(abs(advance(of: character, in: font) - width) < 0.01, "\(family) \(character)")
            }
        }
    }

    @Test func buildingManyFormattersInARowIsSafe() {
        // Regression guard for #21: building formatters back to back, as the
        // tests here do, used to abort inside CoreText under parallel runs.
        for _ in 0..<200 {
            #expect(ScriptFormatter(baseFont: ScriptFormatter.scriptFont(size: 13)).charWidth > 0)
        }
    }

    @Test func characterCueIsIndented() {
        let text = "INT. HOUSE - DAY\n\nMARY\nHello.\n"
        let (attr, fmt) = formatted(text)
        let idx = index(of: "MARY", in: text, attr)
        #expect(paragraphStyle(attr, at: idx)?.firstLineHeadIndent == 22 * fmt.charWidth)
    }

    @Test func dialogueIsIndented() {
        let text = "INT. HOUSE - DAY\n\nMARY\nHello.\n"
        let (attr, fmt) = formatted(text)
        let idx = index(of: "Hello.", in: text, attr)
        #expect(paragraphStyle(attr, at: idx)?.firstLineHeadIndent == 10 * fmt.charWidth)
    }

    @Test(arguments: [
        (ScriptLayout.screenplay, CGFloat(10), CGFloat(45)),
        (ScriptLayout.stagePlay, CGFloat(10), CGFloat(60)),
    ])
    func longDialogueUsesTheLayoutsColumns(layout: ScriptLayout,
                                           left: CGFloat, right: CGFloat) {
        // A line of verse longer than 50 characters: it wraps in either layout,
        // so the paragraph's indents must hold on every line, not only the first.
        let line = "Is this a dagger which I see before me, the handle toward my hand?"
        let text = "INT. CASTLE - NIGHT\n\nMACBETH\n\(line)\n"
        let (attr, fmt) = formatted(text, layout: layout)
        let style = paragraphStyle(attr, at: index(of: line, in: text, attr))
        #expect(style?.firstLineHeadIndent == left * fmt.charWidth)
        #expect(style?.headIndent == left * fmt.charWidth)
        #expect(style?.tailIndent == right * fmt.charWidth)
    }

    @Test(arguments: [
        (ScriptLayout.screenplay, CGFloat(16), CGFloat(45)),
        (ScriptLayout.stagePlay, CGFloat(10), CGFloat(55)),
    ])
    func parentheticalUsesTheLayoutsColumns(layout: ScriptLayout,
                                            left: CGFloat, right: CGFloat) {
        let text = "INT. CASTLE - NIGHT\n\nMACBETH\n(aside)\nWhat a night.\n"
        let (attr, fmt) = formatted(text, layout: layout)
        let style = paragraphStyle(attr, at: index(of: "(aside)", in: text, attr))
        #expect(style?.headIndent == left * fmt.charWidth)
        #expect(style?.tailIndent == right * fmt.charWidth)
    }

    @Test func stagePlayKeepsTheScreenplaysOtherColumns() {
        let screenplay = ScriptLayout.screenplay, stagePlay = ScriptLayout.stagePlay
        #expect(stagePlay.actionRight == screenplay.actionRight)
        #expect(stagePlay.characterLeft == screenplay.characterLeft)
    }

    @Test func aNoteOverSeveralLinesIsMutedOnEveryLine() {
        // The note closes on a page-break line, whose own colour must not
        // paint over the end of the note.
        let text = "She pours. [[is this\ntoo slow?]] ===\n"
        let (attr, _) = formatted(text)
        func color(of needle: String) -> NSColor? {
            attributes(attr, at: index(of: needle, in: text, attr))?.appKit.foregroundColor
        }
        #expect(color(of: "is this") == NSColor.secondaryLabelColor)
        #expect(color(of: "too slow?") == NSColor.secondaryLabelColor)
        #expect(color(of: "===") == NSColor.tertiaryLabelColor)
    }

    @Test func boneyardTextIsFaint() {
        let text = "Hello /* cut */ there.\n/*\nGone.\n*/\n"
        let (attr, _) = formatted(text)
        func color(of needle: String) -> NSColor? {
            attributes(attr, at: index(of: needle, in: text, attr))?.appKit.foregroundColor
        }
        #expect(color(of: "cut") == NSColor.tertiaryLabelColor)
        #expect(color(of: "Gone.") == NSColor.tertiaryLabelColor)
        #expect(color(of: "there.") == NSColor.textColor)
    }

    @Test func boneyardTextStaysFaintInANoteAndWithTheHighlight() {
        let text = "MARY\nHello [[a /* cut */ note]] there.\n"
        let (plain, _) = formatted(text)
        let inNote = attributes(plain, at: index(of: "cut", in: text, plain))?.appKit.foregroundColor
        #expect(inNote == NSColor.tertiaryLabelColor, "the boneyard colour wins over the note's")

        let (highlighted, _) = formatted(text, highlightingSurtitled: true)
        // Dialogue stays opaque with the highlight, but hidden text dims.
        #expect(foregroundAlpha(highlighted, at: index(of: "Hello", in: text, highlighted)) == 1.0)
        #expect(foregroundAlpha(highlighted, at: index(of: "cut", in: text, highlighted)) == 0.3)
    }

    @Test func starsInABoneyardAreNotEmphasis() {
        // Without skipping it, `/*` would open italic and the star inside
        // close it, leaving `*word*` unbalanced.
        let text = "/* * */ *word*\n"
        let (attr, _) = formatted(text)
        let f = font(attr, at: index(of: "word", in: text, attr))
        #expect(f?.fontDescriptor.symbolicTraits.contains(.italic) == true)
    }

    @Test func sceneHeadingIsBold() {
        let text = "INT. HOUSE - DAY\n\nAction.\n"
        let (attr, _) = formatted(text)
        let f = font(attr, at: attr.startIndex)
        #expect(f?.fontDescriptor.symbolicTraits.contains(.bold) == true)
    }

    @Test func actionIsNotBold() {
        let text = "INT. HOUSE - DAY\n\nAction line.\n"
        let (attr, _) = formatted(text)
        let idx = index(of: "Action line.", in: text, attr)
        let f = font(attr, at: idx)
        #expect(f?.fontDescriptor.symbolicTraits.contains(.bold) == false)
    }

    @Test func transitionIsRightAligned() {
        let text = "Action.\n\nCUT TO:\n\nINT. NEXT - DAY\n"
        let (attr, _) = formatted(text)
        let idx = index(of: "CUT TO:", in: text, attr)
        #expect(paragraphStyle(attr, at: idx)?.alignment == .right)
    }

    @Test func inlineItalicEmphasisAppliesItalicFont() {
        let text = "INT. HOUSE - DAY\n\nMARY\nIt's a *long* day.\n"
        let (attr, _) = formatted(text)
        // Index of the "l" inside "*long*".
        let idx = index(of: "long", in: text, attr)
        let f = font(attr, at: idx)
        #expect(f?.fontDescriptor.symbolicTraits.contains(.italic) == true)
    }

    @Test func escapedMarkersAreNotEmphasis() {
        let text = #"Not \*italic\*, not \*\*bold\*\*, not \_underlined\_."# + "\n"
        let (attr, _) = formatted(text)
        for word in ["italic", "bold", "underlined"] {
            let idx = index(of: word, in: text, attr)
            let traits = font(attr, at: idx)?.fontDescriptor.symbolicTraits
            #expect(traits?.contains(.italic) == false, "\(word)")
            #expect(traits?.contains(.bold) == false, "\(word)")
            #expect(attributes(attr, at: idx)?.appKit.underlineStyle == nil, "\(word)")
        }
        #expect(String(attr.characters) == text, "the backslashes stay visible")
    }

    @Test func anEscapedMarkerBesideARealOne() {
        // `\*` inside real emphasis is a literal star; it doesn't close it.
        let text = #"*a \* star* and \*plain\*"# + "\n"
        let (attr, _) = formatted(text)
        func isItalic(_ needle: String) -> Bool? {
            font(attr, at: index(of: needle, in: text, attr))?
                .fontDescriptor.symbolicTraits.contains(.italic)
        }
        #expect(isItalic("a ") == true)
        #expect(isItalic("star") == true)
        #expect(isItalic("plain") == false)
    }

    @Test func aBackslashBeforeOtherTextIsJustText() {
        let text = #"A \ path *and italic*"# + "\n"
        let (attr, _) = formatted(text)
        let f = font(attr, at: index(of: "and italic", in: text, attr))
        #expect(f?.fontDescriptor.symbolicTraits.contains(.italic) == true)
    }

    @Test func emphasisMarkersStayVisible() {
        // Fountain shows emphasis markers while editing — they must survive styling.
        let text = "INT. HOUSE - DAY\n\nMARY\nIt's a *long* _slow_ day.\n"
        let (attr, _) = formatted(text)
        let rendered = String(attr.characters)
        #expect(rendered.contains("*long*"))
        #expect(rendered.contains("_slow_"))
        #expect(rendered == text)
    }

    @Test func highlightingDimsNonSurtitledLines() {
        let text = "INT. HOUSE - DAY\n\nA kettle boils.\n\nMARY\nHello there.\n"
        let (attr, _) = formatted(text, highlightingSurtitled: true)

        let action = index(of: "A kettle boils.", in: text, attr)
        let cue = index(of: "MARY", in: text, attr)
        // Action and the character cue are not surtitled — both fade.
        #expect(foregroundAlpha(attr, at: action) == 0.3)
        #expect(foregroundAlpha(attr, at: cue) == 0.3)
    }

    @Test func highlightingKeepsSurtitledLinesOpaque() {
        let text = "MARY\nHello there.\n\n~Singing in the rain\n"
        let (attr, _) = formatted(text, highlightingSurtitled: true)

        let dialogue = index(of: "Hello there.", in: text, attr)
        let lyric = index(of: "Singing", in: text, attr)
        #expect(foregroundAlpha(attr, at: dialogue) == 1.0)
        #expect(foregroundAlpha(attr, at: lyric) == 1.0)
    }

    @Test func highlightingKeepsDisplayCuesOpaque() {
        // A standalone (THUNDER) is surtitled, so it stays bright while the
        // surrounding action dims.
        let text = "A door creaks.\n\n(THUNDER)\n\nA kettle boils.\n"
        let (attr, _) = formatted(text, highlightingSurtitled: true)

        let cue = index(of: "(THUNDER)", in: text, attr)
        let action = index(of: "A kettle boils.", in: text, attr)
        #expect(foregroundAlpha(attr, at: cue) == 1.0)
        #expect(foregroundAlpha(attr, at: action) == 0.3)
    }

    /// The foreground colour at `idx`.
    private func foreground(_ attr: AttributedString,
                            at idx: AttributedString.Index) -> NSColor? {
        attributes(attr, at: idx)?.appKit.foregroundColor
    }

    @Test func noteLineIsMuted() {
        let text = "A kettle boils.\n\n[[check this]]\n"
        let (attr, _) = formatted(text)
        #expect(foreground(attr, at: index(of: "[[check this]]", in: text, attr))
                == .secondaryLabelColor)
        #expect(foreground(attr, at: index(of: "A kettle", in: text, attr)) == .textColor)
    }

    @Test func inlineNoteIsMutedButItsLineIsNot() {
        let text = "MARY\nHello. [[caption: break]]\n"
        let (attr, _) = formatted(text)
        #expect(foreground(attr, at: index(of: "[[caption", in: text, attr))
                == .secondaryLabelColor)
        #expect(foreground(attr, at: index(of: "Hello.", in: text, attr)) == .textColor)
    }

    @Test func highlightingDimsNotesInsideSurtitledLines() {
        // A note is never surtitled, even when the line it sits on is.
        let text = "MARY\nHello. [[caption: break]]\n\n[[a note line]]\n"
        let (attr, _) = formatted(text, highlightingSurtitled: true)
        #expect(foregroundAlpha(attr, at: index(of: "Hello.", in: text, attr)) == 1.0)
        #expect(foregroundAlpha(attr, at: index(of: "[[caption", in: text, attr)) == 0.3)
        #expect(foregroundAlpha(attr, at: index(of: "[[a note line", in: text, attr)) == 0.3)
    }

    @Test func nothingDimsWhenHighlightDisabled() {
        let text = "INT. HOUSE - DAY\n\nA kettle boils.\n"
        let (attr, _) = formatted(text)
        let action = index(of: "A kettle boils.", in: text, attr)
        #expect(foregroundAlpha(attr, at: action) == 1.0)
    }

    @Test func everyCharacterIsMonospaced() {
        let text = "INT. HOUSE - DAY\n\nAction with words.\n"
        let (attr, _) = formatted(text)
        var allFixedPitch = true
        for run in attr.runs {
            guard let f = appKitAttributes(run.attributes)[.font] as? NSFont else { continue }
            if !f.fontDescriptor.symbolicTraits.contains(.monoSpace) {
                // Courier reports fixed pitch via the trait; tolerate fonts that
                // don't set it by also accepting equal advance widths.
                let a = ("i" as NSString).size(withAttributes: [.font: f]).width
                let b = ("W" as NSString).size(withAttributes: [.font: f]).width
                if abs(a - b) > 0.01 { allFixedPitch = false }
            }
        }
        #expect(allFixedPitch)
    }

    @Test func utf16OffsetsRoundTripThroughAttributedStringIndices() {
        // The formatter maps parser UTF-16 offsets onto AttributedString indices;
        // that mapping must be lossless in both directions.
        let text = "INT. HOUSE - DAY\n\nMARY\nHello.\n"
        let attr = AttributedString(text)
        let ns = (text as NSString).range(of: "MARY")
        let range = Range(ns, in: attr)!
        #expect(NSRange(range, in: attr) == ns)
    }
}
