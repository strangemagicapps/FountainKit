//
//  ScriptFormatter.swift
//  FountainUI
//
//  Applies screenplay-style typography to an `NSTextStorage`: a fixed-width
//  font for every line, per-element indents/justification that approximate a
//  printed US screenplay page, and inline emphasis (*italic*, **bold**,
//  _underline_).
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

    // MARK: - Applying styles

    /// Re-style the entire text storage according to its Fountain structure.
    /// Wrapped in a single begin/endEditing pass so layout updates once.
    func applyStyles(to storage: NSTextStorage) {
        let fullRange = NSRange(location: 0, length: storage.length)
        guard fullRange.length > 0 else { return }

        let lines = FountainParser.parse(storage.string)

        storage.beginEditing()

        // Reset to a clean baseline (clears stale emphasis/indents).
        storage.setAttributes([
            .font: baseFont,
            .foregroundColor: NSColor.textColor,
        ], range: fullRange)

        for line in lines {
            let attrs = attributes(for: line.element)
            storage.addAttributes(attrs, range: line.range)

            // Fade the lines a performance would not surtitle, leaving the
            // surtitled lines at full strength. Applied over the element's own
            // colour so an already-muted line (a synopsis, say) only dims further.
            if highlightsSurtitledLines, !line.element.isSurtitled {
                storage.addAttribute(.foregroundColor,
                                     value: dimmed(colorOf(attrs)),
                                     range: line.range)
            }

            switch line.element {
            case .empty, .pageBreak, .section, .synopsis:
                break // no inline emphasis in structural lines
            default:
                applyEmphasis(in: storage, lineRange: line.range)
            }
        }

        storage.endEditing()
    }

    // MARK: - Per-element attributes

    private func attributes(for element: FountainElement) -> [NSAttributedString.Key: Any] {
        switch element {
        case .empty, .action:
            return [.paragraphStyle: paragraph(head: 0, tail: Column.actionRight)]

        case .titlePage:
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
                .paragraphStyle: paragraph(head: Column.dialogueLeft, tail: Column.dialogueRight),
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
                .paragraphStyle: paragraph(head: 0, tail: Column.actionRight, alignment: .center),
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

    /// The foreground colour an element's attributes set, or the default text
    /// colour when they leave it to the baseline.
    private func colorOf(_ attrs: [NSAttributedString.Key: Any]) -> NSColor {
        (attrs[.foregroundColor] as? NSColor) ?? .textColor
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
    private func applyEmphasis(in storage: NSTextStorage, lineRange: NSRange) {
        let ns = storage.string as NSString
        let units = Array(ns.substring(with: lineRange).utf16)
        let star: UInt16 = 42      // *
        let underscore: UInt16 = 95 // _

        var boldStart: Int? = nil
        var italicStart: Int? = nil
        var underlineStart: Int? = nil

        var i = 0
        while i < units.count {
            let c = units[i]
            if c == star {
                var run = 1
                while i + run < units.count && units[i + run] == star { run += 1 }
                let markerStart = i
                let contentStart = i + run

                // run==1 → italic, ==2 → bold, >=3 → bold + italic
                let toggleBold = run >= 2
                let toggleItalic = run == 1 || run >= 3

                if toggleBold {
                    if let s = boldStart {
                        addTrait(.boldFontMask, in: storage,
                                 from: s, to: markerStart, base: lineRange.location)
                        boldStart = nil
                    } else {
                        boldStart = contentStart
                    }
                }
                if toggleItalic {
                    if let s = italicStart {
                        addTrait(.italicFontMask, in: storage,
                                 from: s, to: markerStart, base: lineRange.location)
                        italicStart = nil
                    } else {
                        italicStart = contentStart
                    }
                }
                i += run
            } else if c == underscore {
                if let s = underlineStart {
                    let r = NSRange(location: lineRange.location + s, length: i - s)
                    storage.addAttribute(.underlineStyle,
                                         value: NSUnderlineStyle.single.rawValue, range: r)
                    underlineStart = nil
                } else {
                    underlineStart = i + 1
                }
                i += 1
            } else {
                i += 1
            }
        }
    }

    private func addTrait(_ trait: NSFontTraitMask,
                          in storage: NSTextStorage,
                          from start: Int, to end: Int, base: Int) {
        guard end > start else { return }
        let range = NSRange(location: base + start, length: end - start)
        storage.enumerateAttribute(.font, in: range) { value, subrange, _ in
            let current = (value as? NSFont) ?? baseFont
            let converted = NSFontManager.shared.convert(current, toHaveTrait: trait)
            storage.addAttribute(.font, value: converted, range: subrange)
        }
    }
}
