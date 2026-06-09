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
//  Storing those two AppKit types as attribute values draws expected Swift 6
//  "conformance of NSFont/NSParagraphStyle to Sendable is unavailable"
//  warnings: both are explicitly non-`Sendable`. It is safe here — the whole
//  type is `@MainActor` and the string is bridged to NSTextStorage on the main
//  actor — but there is no clean per-site suppression for explicitly
//  non-Sendable values.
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

    private static func measureCharWidth(_ font: NSFont) -> CGFloat {
        let w = ("0" as NSString).size(withAttributes: [.font: font]).width
        return w > 0 ? w : font.pointSize * 0.6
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
        var base = AttributeContainer()
        base.appKit.font = baseFont
        base.appKit.foregroundColor = .textColor
        attr.setAttributes(base)

        for line in lines {
            guard let range = range(of: line.range, in: attr) else { continue }

            let container = attributes(for: line.element)
            attr[range].mergeAttributes(container)

            // Fade the lines a performance would not surtitle, leaving the
            // surtitled lines at full strength. Applied over the element's own
            // colour so an already-muted line (a synopsis, say) only dims further.
            if highlightsSurtitledLines, !line.element.isSurtitled {
                attr[range].appKit.foregroundColor = dimmed(colorOf(container))
            }

            switch line.element {
            case .empty, .pageBreak, .section, .synopsis:
                break // no inline emphasis in structural lines
            default:
                applyEmphasis(in: &attr, lineRange: range)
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

    private func attributes(for element: FountainElement) -> AttributeContainer {
        var c = AttributeContainer()
        switch element {
        case .empty, .action, .titlePage:
            c.appKit.paragraphStyle = paragraph(head: 0, tail: Column.actionRight)

        case .sceneHeading:
            c.appKit.paragraphStyle = paragraph(head: 0, tail: Column.actionRight,
                                                spacingBefore: charWidth)
            c.appKit.font = bold(baseFont)

        case .character:
            c.appKit.paragraphStyle = paragraph(head: Column.characterLeft,
                                                tail: Column.actionRight)

        case .parenthetical:
            c.appKit.paragraphStyle = paragraph(head: Column.parenLeft,
                                                tail: Column.parenRight)

        case .dialogue:
            c.appKit.paragraphStyle = paragraph(head: Column.dialogueLeft,
                                                tail: Column.dialogueRight)

        case .lyric:
            c.appKit.paragraphStyle = paragraph(head: Column.dialogueLeft,
                                                tail: Column.dialogueRight)
            c.appKit.font = italic(baseFont)

        case .transition:
            c.appKit.paragraphStyle = paragraph(head: 0, tail: Column.actionRight,
                                                alignment: .right, spacingBefore: charWidth)

        case .centered:
            c.appKit.paragraphStyle = paragraph(head: 0, tail: Column.actionRight,
                                                alignment: .center)

        case .cue:
            // A standalone display cue (sound effect / stage direction): action
            // margin in italic so it reads as distinct from ordinary action.
            c.appKit.paragraphStyle = paragraph(head: 0, tail: Column.actionRight)
            c.appKit.font = italic(baseFont)

        case .pageBreak:
            c.appKit.paragraphStyle = paragraph(head: 0, tail: Column.actionRight,
                                                alignment: .center)
            c.appKit.foregroundColor = .tertiaryLabelColor

        case .section:
            c.appKit.paragraphStyle = paragraph(head: 0, tail: Column.actionRight)
            c.appKit.font = bold(baseFont)
            c.appKit.foregroundColor = .secondaryLabelColor

        case .synopsis:
            c.appKit.paragraphStyle = paragraph(head: 0, tail: Column.actionRight)
            c.appKit.font = italic(baseFont)
            c.appKit.foregroundColor = .secondaryLabelColor
        }
        return c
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

    /// The foreground colour an element's attributes set, or the default text
    /// colour when they leave it to the baseline.
    private func colorOf(_ container: AttributeContainer) -> NSColor {
        container.appKit.foregroundColor ?? .textColor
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
        let runs = attr[start..<end].runs.map {
            (range: $0.range, font: $0.appKit.font ?? baseFont)
        }
        for run in runs {
            attr[run.range].appKit.font = NSFontManager.shared.convert(run.font, toHaveTrait: trait)
        }
    }
}
