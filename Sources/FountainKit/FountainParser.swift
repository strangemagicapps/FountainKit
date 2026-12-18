//
//  FountainParser.swift
//  FountainKit
//
//  A self-contained, line-based classifier for the Fountain screenplay
//  markup language (https://fountain.io). Fountain is a plain-text format,
//  so a document's raw text is always the source of truth — this parser
//  exists only to recognise the *element type* of each line so a renderer
//  can apply script-style margins and emphasis, or build an outline.
//
//  The package is Foundation-only and fully `Sendable`, so parsing can run
//  on any thread or actor.
//

import Foundation

/// The kind of screenplay element a single line represents.
///
/// Classification is performed per line (i.e. per paragraph in a text
/// storage) because layout attributes such as indents are applied at
/// paragraph granularity.
public enum FountainElement: Equatable, Sendable {
    case empty
    case titlePage
    case sceneHeading
    case action
    case character
    case dialogue
    case parenthetical
    /// A standalone `(...)` or `[...]` display item outside dialogue — a sound
    /// effect or stage cue (e.g. `(THUNDER)` or `[THUNDER]`) that is surtitled
    /// but never spoken. A Fountain note, `[[...]]`, is never a cue.
    case cue
    case transition
    case centered
    case lyric
    case section(level: Int)
    case synopsis
    case pageBreak
    /// A line holding nothing but one or more Fountain notes, `[[...]]` — a
    /// message to a collaborator that is never performed or printed. The
    /// notes themselves are on ``ParsedLine/notes``. A note line inside a
    /// dialogue block does not end it.
    case note
}

public extension FountainElement {
    /// Whether this element is heard spoken aloud by the audience — dialogue
    /// or sung lyrics — as opposed to structure, stage directions, or cues
    /// that are read silently or never voiced.
    ///
    /// This is the single definition of "spoken" shared by anything that
    /// captions or highlights performed speech, so the set can't drift between
    /// callers.
    var isSpokenAloud: Bool {
        switch self {
        case .dialogue, .lyric:
            return true
        default:
            return false
        }
    }

    /// Whether this element is shown to the audience as a surtitle — dialogue,
    /// sung lyrics, or a non-verbal display cue like `(THUNDER)`. A superset of
    /// ``isSpokenAloud``: a cue is surtitled but never spoken.
    ///
    /// Surtitling and the editor's highlight mode select on this, so the
    /// displayed set stays in one place and can't drift between callers.
    var isSurtitled: Bool {
        switch self {
        case .dialogue, .lyric, .cue:
            return true
        default:
            return false
        }
    }


    var systemImage: String {
        switch self {
        case .empty:
            "circle.dotted"
        case .titlePage:
            "text.document"
        case .sceneHeading:
            "play.rectangle"
        case .action:
            "text.justify.leading"
        case .character:
            "person"
        case .dialogue:
            "quote.bubble"
        case .parenthetical:
            "info.bubble"
        case .cue:
            "speaker.wave.2"
        case .transition:
            "arrow.right.square"
        case .centered:
            "text.aligncenter"
        case .lyric:
            "music.note"
        case .section(_):
            "number.sign"
        case .synopsis:
            "list.bullet.rectangle"
        case .pageBreak:
            "scissors"
        case .note:
            "note.text"
        }

    }

    /// A short human label for this element type, suitable for a gutter or
    /// inspector. `nil` for ``empty`` so blank lines stay unlabelled.
    var displayName: String? {
        switch self {
        case .empty:
            nil
        case .titlePage:
            "Title"
        case .sceneHeading:
            "Scene"
        case .action:
            "Action"
        case .character:
            "Character"
        case .dialogue:
            "Dialogue"
        case .parenthetical:
            "Parenthetical"
        case .cue:
            "Cue"
        case .transition:
            "Transition"
        case .centered:
            "Centered"
        case .lyric:
            "Lyric"
        case .section:
            "Section"
        case .synopsis:
            "Synopsis"
        case .pageBreak:
            "Page Break"
        case .note:
            "Note"
        }
    }
}

/// A single classified line: its element type plus the UTF-16 offset range
/// of the whole line including its terminator. Offsets are UTF-16 units so
/// they line up directly with `NSTextStorage` / `NSRange` and an
/// `AttributedString`'s UTF-16 view; an `Int` range stays trivially `Sendable`
/// (a `String.Index` would not, as it is only valid against its own string).
public struct ParsedLine: Equatable, Sendable {
    public let range: Range<Int>
    public let element: FountainElement

    /// The Fountain notes on this line, in order. A line that is nothing but
    /// notes is a ``FountainElement/note``; any other line keeps its own
    /// element and carries its inline notes here, so `Hello. [[a note]]` is
    /// still dialogue.
    public let notes: [Note]

    public init(range: Range<Int>, element: FountainElement, notes: [Note] = []) {
        self.range = range
        self.element = element
        self.notes = notes
    }
}

/// A Fountain note, `[[...]]`: text for collaborators that is never
/// performed or printed.
///
/// FountainKit gives the note's text as written and attaches no meaning to
/// it; conventions layered on top, such as a `caption:` prefix, are for the
/// caller to read. A note must open and close on the same line.
public struct Note: Equatable, Sendable {
    /// What is between the brackets, with surrounding whitespace trimmed.
    public let text: String

    /// UTF-16 offsets of the whole note, brackets included.
    public let range: Range<Int>

    public init(text: String, range: Range<Int>) {
        self.text = text
        self.range = range
    }
}

/// A navigable heading (scene heading or `#` section) for an outline view.
public struct OutlineItem: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case scene
        case section(level: Int)
    }

    /// Character offset (UTF-16) of the heading's first character.
    public let location: Int
    /// Display title with leading markers (`.` or `#`) stripped.
    public let title: String
    public let kind: Kind

    public init(location: Int, title: String, kind: Kind) {
        self.location = location
        self.title = title
        self.kind = kind
    }

    public var id: Int { location }

    public var isScene: Bool {
        if case .scene = kind { return true }
        return false
    }

    /// Nesting depth for display indentation (scenes and top-level sections = 0).
    public var indentLevel: Int {
        switch kind {
        case .scene: return 0
        case .section(let level): return max(0, level - 1)
        }
    }
}

/// Stateless Fountain line classifier. All methods are pure.
public enum FountainParser {

    /// Classify every line of `text`, returning one `ParsedLine` per line in
    /// document order.
    public static func parse(_ text: String) -> [ParsedLine] {
        let lines = splitLines(text)
        guard !lines.isEmpty else { return [] }

        let titlePageEnd = titlePageEndIndex(in: lines)

        var result: [ParsedLine] = []
        result.reserveCapacity(lines.count)

        var inDialogue = false

        for i in lines.indices {
            // Classify the line as though its notes weren't there: a note never
            // changes what kind of line it sits on.
            let (notes, withoutNotes) = extractNotes(from: lines[i])
            let trimmed = withoutNotes.trimmingCharacters(in: .whitespaces)
            let isEmpty = trimmed.isEmpty
            let prevEmpty = i == 0 || lines[i - 1].content.trimmingCharacters(in: .whitespaces).isEmpty
            let nextEmpty = i == lines.count - 1 || lines[i + 1].content.trimmingCharacters(in: .whitespaces).isEmpty

            let element: FountainElement

            if i < titlePageEnd {
                element = .titlePage
                inDialogue = false
            } else if isEmpty, !notes.isEmpty {
                // Nothing but notes. Leaves `inDialogue` alone: a note between
                // two lines of a speech does not end the speech.
                element = .note
            } else if isEmpty {
                element = .empty
                inDialogue = false
            } else if isPageBreak(trimmed) {
                element = .pageBreak
                inDialogue = false
            } else if trimmed.hasPrefix("#") {
                element = .section(level: leadingCount(of: "#", in: trimmed))
                inDialogue = false
            } else if trimmed.hasPrefix("=") {
                // A leading "=" that isn't a page break is a synopsis.
                element = .synopsis
                inDialogue = false
            } else if isCentered(trimmed) {
                element = .centered
                inDialogue = false
            } else if let forced = forcedElement(trimmed) {
                element = forced
                inDialogue = (forced == .character)
            } else if isSceneHeading(trimmed, prevEmpty: prevEmpty) {
                element = .sceneHeading
                inDialogue = false
            } else if isTransition(trimmed, prevEmpty: prevEmpty, nextEmpty: nextEmpty) {
                element = .transition
                inDialogue = false
            } else if inDialogue {
                element = isParenthetical(trimmed) ? .parenthetical : .dialogue
                // Remain in the dialogue block until a blank line resets it.
            } else if isParenthetical(trimmed) {
                // A wholly-parenthetical line outside dialogue is a standalone
                // display cue (sound effect / stage direction), not a
                // dialogue parenthetical.
                element = .cue
                inDialogue = false
            } else if isCharacterCue(trimmed, prevEmpty: prevEmpty, nextEmpty: nextEmpty) {
                element = .character
                inDialogue = true
            } else {
                element = .action
                inDialogue = false
            }

            result.append(ParsedLine(range: lines[i].fullRange, element: element, notes: notes))
        }

        return result
    }

    /// Extract the navigable outline (scene headings and `#` sections) from
    /// `text`, in document order.
    public static func outline(from text: String) -> [OutlineItem] {
        let ns = text as NSString
        var items: [OutlineItem] = []
        for line in parse(text) {
            let nsRange = NSRange(location: line.range.lowerBound, length: line.range.count)
            switch line.element {
            case .sceneHeading:
                var title = ns.substring(with: nsRange)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if title.hasPrefix(".") { title.removeFirst() }
                items.append(OutlineItem(location: line.range.lowerBound,
                                         title: title, kind: .scene))
            case .section(let level):
                var title = ns.substring(with: nsRange)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                title = String(title.drop(while: { $0 == "#" }))
                    .trimmingCharacters(in: .whitespaces)
                items.append(OutlineItem(location: line.range.lowerBound,
                                         title: title, kind: .section(level: level)))
            default:
                break
            }
        }
        return items
    }

    // MARK: - Line splitting

    private struct Line {
        let fullRange: Range<Int>   // UTF-16 offsets, includes the line terminator
        let content: String         // excludes the line terminator
    }

    private static func splitLines(_ text: String) -> [Line] {
        let ns = text as NSString
        let length = ns.length
        guard length > 0 else { return [] }

        var lines: [Line] = []
        var location = 0
        while location < length {
            var start = 0, end = 0, contentsEnd = 0
            ns.getLineStart(&start, end: &end, contentsEnd: &contentsEnd,
                            for: NSRange(location: location, length: 0))
            let content = ns.substring(with: NSRange(location: start, length: contentsEnd - start))
            lines.append(Line(fullRange: start..<end, content: content))
            if end == location { break } // safety against non-advancing ranges
            location = end
        }
        return lines
    }

    // MARK: - Notes

    /// The notes on `line`, and its content with them removed.
    ///
    /// A note runs from `[[` to the next `]]` on the same line. An unclosed
    /// `[[` is left as ordinary text, so a note still being typed doesn't
    /// change how the lines below it are read.
    private static func extractNotes(from line: Line) -> (notes: [Note], remainder: String) {
        let content = line.content as NSString
        guard content.range(of: "[[").location != NSNotFound else { return ([], line.content) }

        var notes: [Note] = []
        var remainder = ""
        var cursor = 0
        while cursor < content.length {
            let rest = NSRange(location: cursor, length: content.length - cursor)
            let open = content.range(of: "[[", range: rest)
            guard open.location != NSNotFound else { break }
            let afterOpen = open.location + open.length
            let close = content.range(of: "]]", range: NSRange(location: afterOpen,
                                                               length: content.length - afterOpen))
            guard close.location != NSNotFound else { break }

            remainder += content.substring(with: NSRange(location: cursor,
                                                         length: open.location - cursor))
            let text = content.substring(with: NSRange(location: afterOpen,
                                                       length: close.location - afterOpen))
            let start = line.fullRange.lowerBound + open.location
            let end = line.fullRange.lowerBound + close.location + close.length
            notes.append(Note(text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                              range: start..<end))
            cursor = close.location + close.length
        }
        remainder += content.substring(from: cursor)
        return (notes, remainder)
    }

    // MARK: - Title page

    /// Returns the index of the first line *after* the title-page block, or 0
    /// if the document doesn't begin with a title page. The title page is the
    /// run of lines from the start until the first blank line, and only counts
    /// if the very first line is a `key:` pair.
    private static func titlePageEndIndex(in lines: [Line]) -> Int {
        guard let first = lines.first,
              isTitlePageKey(first.content.trimmingCharacters(in: .whitespaces))
        else { return 0 }

        var i = 0
        while i < lines.count, !lines[i].content.trimmingCharacters(in: .whitespaces).isEmpty {
            i += 1
        }
        return i
    }

    private static func isTitlePageKey(_ trimmed: String) -> Bool {
        guard let colon = trimmed.firstIndex(of: ":") else { return false }
        let key = trimmed[trimmed.startIndex..<colon]
        guard !key.isEmpty else { return false }
        // Keys are letters/digits/spaces/_- only (e.g. "Title", "Draft date").
        return key.allSatisfy { $0.isLetter || $0.isNumber || $0 == " " || $0 == "_" || $0 == "-" }
    }

    // MARK: - Element predicates

    private static func isPageBreak(_ trimmed: String) -> Bool {
        trimmed.count >= 3 && trimmed.allSatisfy { $0 == "=" }
    }

    private static func isCentered(_ trimmed: String) -> Bool {
        trimmed.hasPrefix(">") && trimmed.hasSuffix("<") && trimmed.count >= 2
    }

    /// Handles all forced (escaped) elements: `.scene`, `>transition`,
    /// `@character`, `!action`, `~lyric`.
    private static func forcedElement(_ trimmed: String) -> FountainElement? {
        guard let first = trimmed.first else { return nil }
        switch first {
        case ".":
            // A single leading period forces a scene heading, but "..." (and
            // other multi-dot openings) are ordinary action / ellipses.
            let second = trimmed.dropFirst().first
            return second == "." ? nil : .sceneHeading
        case ">":
            return .transition
        case "@":
            return .character
        case "!":
            return .action
        case "~":
            return .lyric
        default:
            return nil
        }
    }

    private static func isSceneHeading(_ trimmed: String, prevEmpty: Bool) -> Bool {
        guard prevEmpty else { return false }
        let up = trimmed.uppercased()
        let prefixes = ["INT./EXT", "INT/EXT", "INT.", "INT ", "EXT.", "EXT ",
                        "EST.", "EST ", "I/E.", "I/E "]
        return prefixes.contains { up.hasPrefix($0) }
    }

    private static func isTransition(_ trimmed: String, prevEmpty: Bool, nextEmpty: Bool) -> Bool {
        guard prevEmpty, nextEmpty else { return false }
        guard trimmed.hasSuffix("TO:") else { return false }
        return isAllUppercase(trimmed)
    }

    /// A line wholly wrapped in `(...)` or `[...]`.
    ///
    /// Square brackets are accepted alongside round ones because theatre
    /// scripts use them for the same job — a beat inside a speech, a stage or
    /// sound cue on its own. Fountain itself only defines the round form, so
    /// this is a deliberate widening rather than an implementation of the spec.
    ///
    /// `[[...]]` is excluded: double brackets are Fountain's *note* syntax, a
    /// message to a collaborator that is never performed and never printed.
    /// Reading one as a cue would put the writer's private note on screen.
    private static func isParenthetical(_ trimmed: String) -> Bool {
        if trimmed.hasPrefix("(") && trimmed.hasSuffix(")") { return true }
        guard trimmed.hasPrefix("[") && trimmed.hasSuffix("]") else { return false }
        return !isNote(trimmed)
    }

    /// A Fountain note: `[[...]]`.
    private static func isNote(_ trimmed: String) -> Bool {
        trimmed.hasPrefix("[[") && trimmed.hasSuffix("]]") && trimmed.count >= 4
    }

    /// A character cue is an UPPERCASE line preceded by a blank line and
    /// followed by a non-blank line (the dialogue). Extensions in either
    /// bracket, like `(V.O.)` or `[CONT'D]`, and the dual-dialogue caret `^`
    /// are ignored for the uppercase test.
    private static func isCharacterCue(_ trimmed: String, prevEmpty: Bool, nextEmpty: Bool) -> Bool {
        guard prevEmpty, !nextEmpty else { return false }

        var core = trimmed
        if core.hasSuffix("^") { core.removeLast() }
        // Drop extensions in either bracket, e.g. "BOB (on the phone)" or
        // "BOB [V.O.]".
        core = core.replacingOccurrences(of: extensionPattern, with: "",
                                         options: .regularExpression)
        core = core.trimmingCharacters(in: .whitespaces)

        guard core.contains(where: { $0.isLetter }) else { return false }
        return isAllUppercase(core)
    }

    // MARK: - Helpers

    /// A cue extension in either bracket — `(V.O.)`, `[CONT'D]`. Shared so
    /// that anything reading the speaker's name off a cue strips exactly what
    /// ``isCharacterCue`` ignores when deciding whether a line *is* a cue.
    static let extensionPattern = "[\\(\\[].*?[\\)\\]]"

    /// True if the string contains at least one cased letter and no lowercase
    /// letters.
    private static func isAllUppercase(_ s: String) -> Bool {
        var hasCased = false
        for ch in s where ch.isLetter {
            if ch.isLowercase { return false }
            hasCased = true
        }
        return hasCased
    }

    private static func leadingCount(of char: Character, in s: String) -> Int {
        s.prefix { $0 == char }.count
    }
}

public extension [OutlineItem] {
    /// The id of the last heading at or before `caret` — i.e. the heading whose
    /// section the caret currently sits in. Assumes items are in document order.
    func currentHeadingID(forCaretAt caret: Int) -> OutlineItem.ID? {
        var result: OutlineItem.ID?
        for item in self {
            if item.location <= caret {
                result = item.id
            } else {
                break
            }
        }
        return result
    }
}
