//
//  ParsedElement.swift
//  FountainKit
//
//  Fountain elements with their text: what `FountainParser.parse(_:)`
//  classifies line by line, grouped into paragraphs and given the text a
//  caller would show, caption or write back out.
//
//  `parse(_:)` stays a per-line classifier because the editor styles text
//  line by line. This is the shape for everything that works with the script
//  as content, including ``FountainWriter``.
//

import Foundation

/// One Fountain element and its text.
///
/// The text is as written, without the markers that only say what kind of
/// element this is: the `@` that forces a character, `!` for action, `.` for
/// a scene heading, `>` for a transition, `~` for a lyric, the `#`s of a
/// section, the `=` of a synopsis and the `>…<` around centred text. The
/// kind carries that information instead, and ``FountainWriter`` puts a
/// marker back only where the text would otherwise be read as something
/// else.
///
/// Everything else is kept exactly: emphasis, inline `[[notes]]`, a cue's
/// `(V.O.)` extension and dual-dialogue `^`, and the brackets of a
/// parenthetical or display cue. A ``FountainElement/note`` line keeps its
/// `[[…]]`. Each line is trimmed of surrounding whitespace.
public struct ParsedElement: Equatable, Sendable {

    /// What kind of element this is.
    public let kind: FountainElement

    /// The element's text, as described on ``ParsedElement``. An action
    /// paragraph of several lines joins them with `"\n"`; every other element
    /// is a single line. Empty for a ``FountainElement/pageBreak``.
    public let text: String

    /// UTF-16 offsets of the element's lines in the source, terminators
    /// included. `0..<0` for an element built by hand rather than parsed.
    public let range: Range<Int>

    /// The notes in the element's text, in order. They stay in ``text`` too;
    /// this saves parsing them out again.
    public let notes: [Note]

    /// Whether the element is one of the lines under a character cue: the
    /// same lines a ``Speech`` holds. Dialogue and parentheticals only occur
    /// there, but a lyric or a note can sit inside a speech or outside one, so
    /// ``FountainWriter`` needs this to keep it where it was.
    ///
    /// The parser always sets it. `nil`, for an element built by hand, lets
    /// the writer work it out: a dialogue, parenthetical, lyric or note
    /// straight after a cue or another line of its speech joins that speech.
    public let isInDialogue: Bool?

    public init(kind: FountainElement, text: String,
                range: Range<Int> = 0..<0, notes: [Note] = [],
                isInDialogue: Bool? = nil) {
        self.kind = kind
        self.text = text
        self.range = range
        self.notes = notes
        self.isInDialogue = isInDialogue
    }
}

public extension FountainParser {

    /// Every element in `text`, in document order. Blank lines separate
    /// elements and are not elements themselves.
    static func elements(from text: String) -> [ParsedElement] {
        elements(in: parse(text), text: text)
    }

    /// Every element among already-classified lines, in document order.
    ///
    /// Takes the parse rather than redoing it, for callers that also want the
    /// per-line classification.
    static func elements(in parsed: [ParsedLine], text: String) -> [ParsedElement] {
        let ns = text as NSString
        var elements: [ParsedElement] = []
        var previousWasAction = false
        // Whether the next line can continue a speech: true after a cue and
        // after each line of a speech. The same rule `speeches(in:text:)` uses.
        var inSpeech = false

        for line in parsed {
            defer { previousWasAction = line.element == .action }
            let isInDialogue = inSpeech && continuesSpeech(line.element)
            inSpeech = line.element == .character || isInDialogue
            guard line.element != .empty else { continue }

            let content = ns.substring(with: NSRange(location: line.range.lowerBound,
                                                     length: line.range.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let lineText = removingKindMarker(from: content, kind: line.element)

            // Action lines with no blank between them are one paragraph.
            if line.element == .action, previousWasAction, let last = elements.popLast() {
                elements.append(ParsedElement(kind: .action,
                                              text: last.text + "\n" + lineText,
                                              range: last.range.lowerBound..<line.range.upperBound,
                                              notes: last.notes + line.notes,
                                              isInDialogue: false))
            } else {
                elements.append(ParsedElement(kind: line.element, text: lineText,
                                              range: line.range, notes: line.notes,
                                              isInDialogue: isInDialogue))
            }
        }
        return elements
    }

    /// `trimmed` without the marker that says it is a `kind` element.
    private static func removingKindMarker(from trimmed: String,
                                           kind: FountainElement) -> String {
        var text = Substring(trimmed)
        switch kind {
        case .sceneHeading:
            if text.hasPrefix("."), !text.hasPrefix("..") { text.removeFirst() }
        case .character:
            if text.hasPrefix("@") { text.removeFirst() }
        case .action:
            if text.hasPrefix("!") { text.removeFirst() }
        case .transition:
            if text.hasPrefix(">") { text.removeFirst() }
        case .lyric:
            if text.hasPrefix("~") { text.removeFirst() }
        case .section:
            text = text.drop { $0 == "#" }
        case .synopsis:
            if text.hasPrefix("=") { text.removeFirst() }
        case .centered:
            if text.hasPrefix(">") { text.removeFirst() }
            if text.hasSuffix("<") { text.removeLast() }
        case .pageBreak:
            text = ""
        case .empty, .titlePage, .dialogue, .parenthetical, .cue, .note:
            break
        }
        return text.trimmingCharacters(in: .whitespaces)
    }
}
