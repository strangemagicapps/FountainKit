//
//  ScriptFormatter.swift
//  FountainUI
//
//  Builds a screenplay-formatted `AttributedString` from raw Fountain source:
//  a fixed-width font for every line, per-element indents/justification that
//  approximate a printed US screenplay page, and inline emphasis (*italic*,
//  **bold**, _underline_).
//
//  The output is a value-type `AttributedString`; styling lives in the
//  AppKit attribute scope. Most attributes are value-type, but two values stay
//  Cocoa because no value-type equivalent exists: `NSParagraphStyle` (the
//  SwiftUI attribute scope has no head/tail indent, which the screenplay
//  column geometry depends on) and `NSFont` (resolved per family, and the
//  consuming `NSTextStorage` wants it). A thin adapter applies the result to a
//  live text storage — see ``AttributedStringStorageBridge``.
//
//  `NSFont` and `NSParagraphStyle` are explicitly non-`Sendable`, so the typed
//  `container.appKit.font` / `.paragraphStyle` accessors emit "conformance to
//  Sendable is unavailable" warnings under Swift 6 (one per access, ~20 here).
//  They are bridged instead through `[NSAttributedString.Key: Any]`
//  dictionaries — `AttributeContainer(_:)` to write and `Dictionary(_:
//  including:)` to read — whose `Any` values carry no Sendable requirement. The
//  result is identical attributes with no warnings. This is safe: the whole
//  type is `@MainActor` and the string is bridged to `NSTextStorage` on the
//  main actor.
//
//  Margins follow conventional industry layout, measured in character columns
//  from the action (left) margin assuming a 10-character-per-inch typeface:
//
//      Element        left col   right col
//      action            0          60      (6.0")
//      scene heading     0          60
//      character        22          60      (name cue ~3.7" from page edge)
//      parenthetical    16          45
//      dialogue         10          45      (~3.5" wide block)
//      transition     right-aligned within 0…60
//

import AppKit
import FountainKit

@MainActor
struct ScriptFormatter {

    /// Column geometry, in character widths from the action margin.
    private enum Column {
        static let actionRight: CGFloat = 60
        static let characterLeft: CGFloat = 22
        static let parenLeft: CGFloat = 16
        static let parenRight: CGFloat = 45
        static let dialogueLeft: CGFloat = 10
        static let dialogueRight: CGFloat = 45
    }

    let baseFont: NSFont
    /// Width of a single glyph in the (monospaced) base font.
    let charWidth: CGFloat

    /// When `true`, every line that isn't surtitled (dialogue, lyric, or a
    /// display cue) is drawn at reduced opacity, so the lines a live
    /// performance would surtitle stand out at full strength.
    let highlightsSurtitledLines: Bool

    /// Colour of a Fountain note, whether on its own line or inside another.
    private static let noteColor = NSColor.secondaryLabelColor

    /// Opacity applied to non-surtitled lines while ``highlightsSurtitledLines`` is on.
    private static let dimmedOpacity: CGFloat = 0.3

    init(baseFont: NSFont, highlightsSurtitledLines: Bool = false) {
        self.baseFont = baseFont
        self.charWidth = ScriptFormatter.measureCharWidth(baseFont)
        self.highlightsSurtitledLines = highlightsSurtitledLines
    }

    /// Returns the fixed-width editing font: SF Mono (the system monospaced
    /// face). This is deliberately distinct from the Courier typically used
    /// for "clean" exported screenplay PDFs, so the editing surface reads as a
    /// working draft rather than a finished page.
    static func scriptFont(size: CGFloat) -> NSFont {
        .monospacedSystemFont(ofSize: size, weight: .regular)
    }

    /// The advance width of `0` in `font`, read from the font's own glyph
    /// metrics.
    ///
    /// This doesn't measure a string with `size(withAttributes:)`. That path
    /// builds a CoreText typesetter, and under parallel tests it
    /// intermittently aborted inside CoreText while copying an attribute
    /// dictionary that held a nil value (#21). A glyph's advance is the same
    /// number without any typesetting.
    static func measureCharWidth(_ font: NSFont) -> CGFloat {
        var character: UniChar = 0x30   // "0"
        var glyph: CGGlyph = 0
        let width: CGFloat
        if CTFontGetGlyphsForCharacters(font as CTFont, &character, &glyph, 1) {
            width = font.advancement(forCGGlyph: glyph).width
        } else {
            width = 0
        }
        return width > 0 ? width : font.pointSize * 0.6
    }

    // MARK: - Building the styled string

    /// Style `source` according to its Fountain structure, returning a fully
    /// attributed value-type `AttributedString`. Pure: no storage, no mutation,
    /// no side effects.
    func attributedString(for source: String) -> AttributedString {
        attributedString(for: source, lines: FountainParser.parse(source))
    }

    /// As ``attributedString(for:)``, but reusing an already-computed parse so a
    /// caller that also needs the lines (e.g. the editor's gutter) parses once.
    func attributedString(for source: String, lines: [ParsedLine]) -> AttributedString {
        var attr = AttributedString(source)
        guard !source.isEmpty else { return attr }

        // Baseline over the whole string (clears any stale emphasis/indents in
        // a freshly built string and gives every glyph the editing font).
        attr.setAttributes(AttributeContainer([
            .font: baseFont,
            .foregroundColor: NSColor.textColor,
        ]))

        for line in lines {
            guard let range = range(of: line.range, in: attr) else { continue }

            let elementAttributes = attributes(for: line.element)
            attr[range].mergeAttributes(AttributeContainer(elementAttributes))

            // Fade the lines a performance would not surtitle, leaving the
            // surtitled lines at full strength. Applied over the element's own
            // colour so an already-muted line (a synopsis, say) only dims further.
            if highlightsSurtitledLines, !line.element.isSurtitled {
                let elementColor = (elementAttributes[.foregroundColor] as? NSColor) ?? .textColor
                attr[range].appKit.foregroundColor = dimmed(elementColor)
            }

            switch line.element {
            case .empty, .pageBreak, .section, .synopsis:
                break // no inline emphasis in structural lines
            default:
                applyEmphasis(in: &attr, lineRange: range)
            }

            // Mute notes inside another line the way a note line is muted, so
            // `Hello. [[a note]]` doesn't read as one line of dialogue. They are
            // never surtitled, so they also dim with the highlight.
            if line.element != .note {
                for note in line.notes {
                    guard let noteRange = self.range(of: note.range, in: attr) else { continue }
                    attr[noteRange].appKit.foregroundColor = highlightsSurtitledLines
                        ? dimmed(Self.noteColor) : Self.noteColor
                }
            }
        }

        return attr
    }

    /// Map a parser line's UTF-16 offset range onto `attr`'s index space.
    private func range(of offsets: Range<Int>,
                       in attr: AttributedString) -> Range<AttributedString.Index>? {
        let nsRange = NSRange(location: offsets.lowerBound, length: offsets.count)
        return Range(nsRange, in: attr)
    }

    // MARK: - Per-element attributes

    /// The per-element attributes as an `[NSAttributedString.Key: Any]`
    /// dictionary. Built as a dictionary (rather than via `container.appKit.*`)
    /// so the non-`Sendable` `NSFont` / `NSParagraphStyle` values cross as `Any`
    /// and don't trip Swift 6's Sendable-conformance warnings; the caller wraps
    /// it in an `AttributeContainer`.
    private func attributes(for element: FountainElement) -> [NSAttributedString.Key: Any] {
        switch element {
        case .empty, .action, .titlePage:
            return [.paragraphStyle: paragraph(head: 0, tail: Column.actionRight)]

        case .sceneHeading:
            return [
                .paragraphStyle: paragraph(head: 0, tail: Column.actionRight,
                                           spacingBefore: charWidth),
                .font: bold(baseFont),
            ]

        case .character:
            return [.paragraphStyle: paragraph(head: Column.characterLeft,
                                               tail: Column.actionRight)]

        case .parenthetical:
            return [.paragraphStyle: paragraph(head: Column.parenLeft,
                                               tail: Column.parenRight)]

        case .dialogue:
            return [.paragraphStyle: paragraph(head: Column.dialogueLeft,
                                               tail: Column.dialogueRight)]

        case .lyric:
            return [
                .paragraphStyle: paragraph(head: Column.dialogueLeft,
                                           tail: Column.dialogueRight),
                .font: italic(baseFont),
            ]

        case .transition:
            return [.paragraphStyle: paragraph(head: 0, tail: Column.actionRight,
                                               alignment: .right, spacingBefore: charWidth)]

        case .centered:
            return [.paragraphStyle: paragraph(head: 0, tail: Column.actionRight,
                                               alignment: .center)]

        case .cue:
            // A standalone display cue (sound effect / stage direction): action
            // margin in italic so it reads as distinct from ordinary action.
            return [
                .paragraphStyle: paragraph(head: 0, tail: Column.actionRight),
                .font: italic(baseFont),
            ]

        case .pageBreak:
            return [
                .paragraphStyle: paragraph(head: 0, tail: Column.actionRight,
                                           alignment: .center),
                .foregroundColor: NSColor.tertiaryLabelColor,
            ]

        case .section:
            return [
                .paragraphStyle: paragraph(head: 0, tail: Column.actionRight),
                .font: bold(baseFont),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]

        case .synopsis:
            return [
                .paragraphStyle: paragraph(head: 0, tail: Column.actionRight),
                .font: italic(baseFont),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]

        case .note:
            // A note to collaborators: action margin, muted, like a synopsis
            // but upright so the two can be told apart.
            return [
                .paragraphStyle: paragraph(head: 0, tail: Column.actionRight),
                .foregroundColor: Self.noteColor,
            ]
        }
    }

    private func paragraph(head: CGFloat,
                           tail: CGFloat,
                           alignment: NSTextAlignment = .left,
                           spacingBefore: CGFloat = 0) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.firstLineHeadIndent = head * charWidth
        p.headIndent = head * charWidth
        p.tailIndent = tail * charWidth   // positive = distance from leading margin
        p.alignment = alignment
        p.lineHeightMultiple = 1.0
        p.paragraphSpacingBefore = spacingBefore
        return p
    }

    /// `color` at the dimmed opacity, wrapped in a dynamic provider so it
    /// resolves per appearance and keeps tracking light/dark mode rather than
    /// freezing the colour it had when the document was last styled.
    private func dimmed(_ color: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            var resolved = color
            appearance.performAsCurrentDrawingAppearance {
                resolved = color.usingType(.componentBased) ?? color
            }
            return resolved.withAlphaComponent(Self.dimmedOpacity)
        }
    }

    private func bold(_ font: NSFont) -> NSFont {
        NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
    }

    private func italic(_ font: NSFont) -> NSFont {
        NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
    }

    // MARK: - Inline emphasis

    /// Apply `*italic*`, `**bold**`, `***bold-italic***` and `_underline_`
    /// within a single line. Emphasis never crosses a line break, so scanning
    /// per line keeps the toggle state naturally scoped. Markers are left
    /// visible (Fountain editors conventionally show them while editing).
    ///
    /// Indices stay valid throughout: only attributes are mutated, never the
    /// characters, so an `AttributedString.Index` captured up front keeps
    /// pointing at the same position.
    private func applyEmphasis(in attr: inout AttributedString,
                               lineRange: Range<AttributedString.Index>) {
        let chars = attr.characters

        var boldStart: AttributedString.Index?
        var italicStart: AttributedString.Index?
        var underlineStart: AttributedString.Index?

        var i = lineRange.lowerBound
        while i < lineRange.upperBound {
            let c = chars[i]
            if c == "*" {
                // Count the run of consecutive stars.
                var run = 0
                var j = i
                while j < lineRange.upperBound, chars[j] == "*" {
                    run += 1
                    j = chars.index(after: j)
                }
                let markerStart = i
                let contentStart = j

                // run==1 → italic, ==2 → bold, >=3 → bold + italic
                let toggleBold = run >= 2
                let toggleItalic = run == 1 || run >= 3

                if toggleBold {
                    if let s = boldStart {
                        addTrait(.boldFontMask, in: &attr, from: s, to: markerStart)
                        boldStart = nil
                    } else {
                        boldStart = contentStart
                    }
                }
                if toggleItalic {
                    if let s = italicStart {
                        addTrait(.italicFontMask, in: &attr, from: s, to: markerStart)
                        italicStart = nil
                    } else {
                        italicStart = contentStart
                    }
                }
                i = j
            } else if c == "_" {
                if let s = underlineStart {
                    attr[s..<i].appKit.underlineStyle = .single
                    underlineStart = nil
                } else {
                    underlineStart = chars.index(after: i)
                }
                i = chars.index(after: i)
            } else {
                i = chars.index(after: i)
            }
        }
    }

    /// Add a font trait across `[start, end)`, composing with any trait already
    /// present on each run so nested emphasis stacks. Run ranges are collected
    /// before mutating to avoid mutating the string while iterating its runs.
    private func addTrait(_ trait: NSFontTraitMask,
                          in attr: inout AttributedString,
                          from start: AttributedString.Index,
                          to end: AttributedString.Index) {
        guard start < end else { return }
        // Read each run's font via the `[Key: Any]` bridge so the non-Sendable
        // `NSFont` value never goes through the warning-emitting typed accessor.
        let runs = attr[start..<end].runs.map { run -> (range: Range<AttributedString.Index>, font: NSFont) in
            let attributes = (try? Dictionary(run.attributes, including: \.appKit)) ?? [:]
            return (run.range, (attributes[.font] as? NSFont) ?? baseFont)
        }
        for run in runs {
            let converted = NSFontManager.shared.convert(run.font, toHaveTrait: trait)
            attr[run.range].mergeAttributes(AttributeContainer([.font: converted]))
        }
    }
}
