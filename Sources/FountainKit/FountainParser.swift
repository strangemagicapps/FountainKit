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
    /// message to a collaborator that is never performed or printed — or
    /// part of a note that spans several lines. The notes themselves are on
    /// ``ParsedLine/notes``. A note line inside a dialogue block does not end
    /// it.
    case note
    /// A line wholly inside a boneyard, `/* … */`: text the writer has
    /// hidden from the script. It is read as though it weren't there, so it
    /// neither ends a speech nor counts as a blank line. The hidden parts of
    /// any line are on ``ParsedLine/boneyardRanges``.
    case boneyard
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
        case .boneyard:
            "eye.slash"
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
        case .boneyard:
            "Boneyard"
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
    ///
    /// A note that spans several lines is on every line it touches, each time
    /// with its whole ``Note/range``. To find the part of this line inside
    /// it, clamp that range to ``range``. The lines wholly inside the note
    /// are ``FountainElement/note`` lines.
    public let notes: [Note]

    /// The parts of this line inside a boneyard, `/* … */`, as UTF-16
    /// offsets, in order. Each is clamped to this line and leaves out the
    /// line terminator, so removing them from the line's text gives what is
    /// left once hidden text is taken out. A line wholly inside a boneyard is
    /// a ``FountainElement/boneyard``; any other line is classified by its
    /// visible text.
    ///
    /// A boneyard can sit inside a note, so these ranges can overlap a range
    /// in ``notes``. To take both out of the line, merge the ranges first.
    public let boneyardRanges: [Range<Int>]

    public init(range: Range<Int>, element: FountainElement, notes: [Note] = [],
                boneyardRanges: [Range<Int>] = []) {
        self.range = range
        self.element = element
        self.notes = notes
        self.boneyardRanges = boneyardRanges
    }
}

/// A Fountain note, `[[...]]`: text for collaborators that is never
/// performed or printed.
///
/// FountainKit gives the note's text as written and attaches no meaning to
/// it; conventions layered on top, such as a `caption:` prefix, are for the
/// caller to read.
///
/// A note can span several lines, as the Fountain spec allows. It cannot
/// cross a blank line: a blank line inside a note is written as two spaces.
/// A `[[` with no `]]` before the next blank line is ordinary text, so a note
/// that is still being typed doesn't change how the lines below it are read.
public struct Note: Equatable, Sendable {
    /// What is between the brackets. Each line is trimmed of surrounding
    /// whitespace, and the lines are joined with `"\n"`, so a two-space line
    /// inside the note is an empty line here.
    public let text: String

    /// UTF-16 offsets of the whole note, brackets included. For a note over
    /// several lines, this runs from the `[[` on its first line to the `]]`
    /// on its last, on every line the note is listed on.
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
    /// Display title with leading markers (`.` or `#`) stripped, and a
    /// scene's number taken off.
    public let title: String
    public let kind: Kind

    /// A scene's number, such as `1A` for `INT. HOUSE - DAY #1A#`, without
    /// the `#`s. `nil` for a scene without one and for a section.
    public let sceneNumber: String?

    public init(location: Int, title: String, kind: Kind, sceneNumber: String? = nil) {
        self.location = location
        self.title = title
        self.kind = kind
        self.sceneNumber = sceneNumber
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
        var lines = splitLines(text)
        guard !lines.isEmpty else { return [] }

        // Hide boneyards first: everything after reads only the visible text.
        hideBoneyards(in: &lines)
        let titlePageEnd = titlePageEndIndex(in: lines)
        let lineNotes = extractNotes(from: lines)
        // Lines with nothing visible left once a boneyard is taken out. They
        // are read as though they weren't there.
        let isHidden = lines.indices.map { i in
            lines[i].touchesBoneyard && !lineNotes[i].touchesNote
                && lineNotes[i].remainder.trimmed.isEmpty
        }
        // For each line, the index of the next line that isn't hidden, so
        // looking past a long boneyard costs nothing per line.
        var nextVisible = Array(repeating: lines.count, count: lines.count)
        for i in lines.indices.dropLast().reversed() {
            nextVisible[i] = isHidden[i + 1] ? nextVisible[i + 1] : i + 1
        }

        var result: [ParsedLine] = []
        result.reserveCapacity(lines.count)

        var inDialogue = false

        for i in lines.indices {
            if isHidden[i] {
                // Wholly in a boneyard. Leaves `inDialogue` alone.
                result.append(ParsedLine(range: lines[i].fullRange, element: .boneyard,
                                         boneyardRanges: lines[i].boneyardRanges))
                continue
            }

            // Classify the line as though its notes weren't there: a note never
            // changes what kind of line it sits on.
            let notes = lineNotes[i].notes
            let trimmed = String(lineNotes[i].remainder.trimmed)
            let isEmpty = trimmed.isEmpty
            // Read from the previous line's classification, so that a blank
            // line kept in a speech with two spaces doesn't count as blank.
            // Look past hidden lines on both sides.
            let prevEmpty = result.last { $0.element != .boneyard }
                .map { $0.element == .empty } ?? true
            let nextEmpty = nextVisible[i] == lines.count || lineNotes[nextVisible[i]].isBlank

            let element: FountainElement

            if i < titlePageEnd {
                element = .titlePage
                inDialogue = false
            } else if isEmpty, lineNotes[i].touchesNote {
                // Nothing but notes, or part of a note over several lines.
                // Leaves `inDialogue` alone: a note between two lines of a
                // speech does not end the speech.
                element = .note
            } else if isEmpty, inDialogue, isKeptBlank(lines[i].visible) {
                // Two spaces keep a blank line inside a speech, as the spec
                // says. The line is dialogue with no text, and the speech goes on.
                element = .dialogue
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
                // A cue opens a speech, and a lyric inside one keeps it going,
                // so a line spoken after a sung one is still dialogue.
                inDialogue = forced == .character || (forced == .lyric && inDialogue)
            } else if isSceneHeading(trimmed, prevEmpty: prevEmpty, nextEmpty: nextEmpty) {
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

            result.append(ParsedLine(range: lines[i].fullRange, element: element, notes: notes,
                                     boneyardRanges: lines[i].boneyardRanges))
        }

        return result
    }

    /// Extract the navigable outline (scene headings and `#` sections) from
    /// `text`, in document order.
    public static func outline(from text: String) -> [OutlineItem] {
        var items: [OutlineItem] = []
        for line in parse(text) {
            switch line.element {
            case .sceneHeading:
                var heading = visibleText(of: line, in: text)[...].trimmed
                if heading.hasPrefix("."), !heading.hasPrefix("..") { heading.removeFirst() }
                let (title, number) = splittingSceneNumber(from: heading)
                items.append(OutlineItem(location: line.range.lowerBound,
                                         title: String(title.trimmed), kind: .scene,
                                         sceneNumber: number))
            case .section(let level):
                let title = visibleText(of: line, in: text).trimmed.drop { $0 == "#" }.trimmed
                items.append(OutlineItem(location: line.range.lowerBound,
                                         title: String(title), kind: .section(level: level)))
            default:
                break
            }
        }
        return items
    }

    // MARK: - Line splitting

    private struct Line {
        let fullRange: Range<Int>   // UTF-16 offsets, includes the line terminator
        /// The line's text, without the terminator. Once boneyards are hidden,
        /// each hidden scalar is replaced by ``hiddenMark`` units of the same
        /// UTF-16 length, so offsets into it are still offsets into the line.
        var content: String
        /// Whether any part of the line is inside a boneyard.
        var touchesBoneyard = false
        /// The parts of the line inside a boneyard, as document offsets.
        var boneyardRanges: [Range<Int>] = []

        /// The line's text with hidden text taken out.
        var visible: String { content.filter { $0 != hiddenMark } }

        /// Whether the line is blank: nothing visible, and no boneyard.
        var isBlank: Bool { !touchesBoneyard && visible.trimmed.isEmpty }
    }

    /// What stands in for hidden text in ``Line/content``. A control
    /// character, so it is a grapheme of its own and never joins its
    /// neighbours.
    private static let hiddenMark: Character = "\u{0}"

    /// Splits `text` into lines. A line ends at `\n`, `\r\n`, `\r`, U+0085
    /// (next line), U+2028 (line separator) or U+2029 (paragraph separator);
    /// a final terminator doesn't start an empty line. Works on Unicode
    /// scalars because Swift reads `\r\n` as one `Character`, and counts
    /// UTF-16 units for the ranges.
    private static func splitLines(_ text: String) -> [Line] {
        let scalars = text.unicodeScalars
        var lines: [Line] = []
        var lineStart = scalars.startIndex
        var lineStartOffset = 0
        var offset = 0
        var index = scalars.startIndex

        while index < scalars.endIndex {
            let scalar = scalars[index]
            let next = scalars.index(after: index)
            offset += scalar.utf16.count

            guard isLineTerminator(scalar) else {
                index = next
                continue
            }
            var end = next
            if scalar == "\r", end < scalars.endIndex, scalars[end] == "\n" {
                end = scalars.index(after: end)
                offset += 1
            }
            lines.append(Line(fullRange: lineStartOffset..<offset,
                              content: String(scalars[lineStart..<index])))
            lineStart = end
            lineStartOffset = offset
            index = end
        }
        if lineStart < scalars.endIndex {
            lines.append(Line(fullRange: lineStartOffset..<offset,
                              content: String(scalars[lineStart...])))
        }
        return lines
    }

    private static func isLineTerminator(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "\n", "\r", "\u{85}", "\u{2028}", "\u{2029}": true
        default: false
        }
    }

    // MARK: - Boneyard

    /// Hides each boneyard, `/* … */`, in `lines`: replaces its text in each
    /// line's content with ``hiddenMark``s and records where it is.
    ///
    /// A boneyard runs from `/*` to the next `*/`, across any number of
    /// lines, blank ones included. A `/*` with no `*/` after it is ordinary
    /// text, so typing `/*` hides nothing until `*/` is typed. Boneyards are
    /// found before notes, so a `[[` or `]]` inside one means nothing.
    private static func hideBoneyards(in lines: inout [Line]) {
        var covered = Array(repeating: [Range<String.Index>](), count: lines.count)
        var touched = Array(repeating: false, count: lines.count)

        var lineIndex = 0
        var searchStart = lines.first?.content.startIndex
        while lineIndex < lines.count {
            let content = lines[lineIndex].content
            guard let start = searchStart,
                  let open = content[start...].firstRange(of: "/*") else {
                lineIndex += 1
                searchStart = lineIndex < lines.count ? lines[lineIndex].content.startIndex : nil
                continue
            }

            // The `*/` that closes it, on this line or a later one.
            var closeLine = lineIndex
            var from = open.upperBound
            var close: Range<String.Index>?
            while closeLine < lines.count {
                if let found = lines[closeLine].content[from...].firstRange(of: "*/") {
                    close = found
                    break
                }
                closeLine += 1
                if closeLine < lines.count { from = lines[closeLine].content.startIndex }
            }
            // Unclosed: no `*/` follows, so no later `/*` can close either.
            guard let close else { break }

            if closeLine == lineIndex {
                covered[lineIndex].append(open.lowerBound..<close.upperBound)
            } else {
                covered[lineIndex].append(open.lowerBound..<content.endIndex)
                for inner in (lineIndex + 1)..<closeLine {
                    let innerContent = lines[inner].content
                    covered[inner].append(innerContent.startIndex..<innerContent.endIndex)
                }
                let last = lines[closeLine].content
                covered[closeLine].append(last.startIndex..<close.upperBound)
            }
            for line in lineIndex...closeLine { touched[line] = true }

            lineIndex = closeLine
            searchStart = close.upperBound
        }

        for index in lines.indices where touched[index] {
            let content = lines[index].content
            let lineStart = lines[index].fullRange.lowerBound
            func documentOffset(_ position: String.Index) -> Int {
                lineStart + content.utf16.distance(from: content.startIndex, to: position)
            }
            var masked = ""
            var position = content.startIndex
            for range in covered[index] {
                masked += content[position..<range.lowerBound]
                for scalar in content[range].unicodeScalars {
                    masked += String(repeating: hiddenMark, count: scalar.utf16.count)
                }
                position = range.upperBound
            }
            masked += content[position...]

            lines[index].boneyardRanges = covered[index]
                .filter { !$0.isEmpty }
                .map { documentOffset($0.lowerBound)..<documentOffset($0.upperBound) }
            lines[index].content = masked
            lines[index].touchesBoneyard = true
        }
    }

    /// The text of `line` in `text`, terminator included, with the parts in a
    /// boneyard taken out.
    static func visibleText(of line: ParsedLine, in text: String) -> String {
        guard !line.boneyardRanges.isEmpty else { return String(text[utf16: line.range]) }
        var visible = ""
        var position = line.range.lowerBound
        for hidden in line.boneyardRanges {
            visible += text[utf16: position..<hidden.lowerBound]
            position = hidden.upperBound
        }
        visible += text[utf16: position..<line.range.upperBound]
        return visible
    }

    // MARK: - Notes

    /// A line's notes, and its content with them taken out.
    private struct LineNotes {
        /// The notes on this line, including any that open on an earlier
        /// line or close on a later one.
        var notes: [Note] = []
        /// The line's content outside any note.
        var remainder = ""
        /// Whether any part of the line is inside a note.
        var touchesNote = false

        /// Whether the line is blank: nothing outside notes, and no note.
        var isBlank: Bool { !touchesNote && remainder.trimmed.isEmpty }
    }

    /// A line of exactly two spaces. The spec uses it to keep a blank line
    /// inside a speech or a note, where an empty line would end it.
    private static func isKeptBlank(_ content: String) -> Bool {
        content == "  "
    }

    /// The notes on each line of `lines`, and each line's content with them
    /// taken out.
    ///
    /// A note runs from `[[` to the next `]]`, on the same line or a later
    /// one. It cannot cross a blank line, other than one kept with two
    /// spaces. A `[[` with no `]]` before a blank line is ordinary text, so a
    /// note still being typed changes nothing until its `]]` is typed, and
    /// then only the lines up to it.
    private static func extractNotes(from lines: [Line]) -> [LineNotes] {
        var covered = Array(repeating: [Range<String.Index>](), count: lines.count)
        var notes = Array(repeating: [Note](), count: lines.count)

        /// The UTF-16 offset in the document of a position in line `index`.
        func documentOffset(line index: Int, _ position: String.Index) -> Int {
            let content = lines[index].content
            return lines[index].fullRange.lowerBound
                + content.utf16.distance(from: content.startIndex, to: position)
        }

        var lineIndex = 0
        var searchStart = lines.first?.content.startIndex
        while lineIndex < lines.count {
            let content = lines[lineIndex].content
            guard let start = searchStart,
                  let open = content[start...].firstRange(of: "[[") else {
                lineIndex += 1
                searchStart = lineIndex < lines.count ? lines[lineIndex].content.startIndex : nil
                continue
            }
            guard let (closeLine, close) = closingBrackets(after: open.upperBound,
                                                           onLine: lineIndex, in: lines) else {
                // Unclosed: the brackets are text. Look for another note after them.
                searchStart = open.upperBound
                continue
            }

            var text: String
            if closeLine == lineIndex {
                text = String(content[open.upperBound..<close.lowerBound].trimmed)
                covered[lineIndex].append(open.lowerBound..<close.upperBound)
            } else {
                var parts = [content[open.upperBound...].trimmed]
                covered[lineIndex].append(open.lowerBound..<content.endIndex)
                for inner in (lineIndex + 1)..<closeLine {
                    let innerContent = lines[inner].content
                    parts.append(innerContent.trimmed)
                    covered[inner].append(innerContent.startIndex..<innerContent.endIndex)
                }
                let last = lines[closeLine].content
                parts.append(last[..<close.lowerBound].trimmed)
                covered[closeLine].append(last.startIndex..<close.upperBound)
                text = String(parts.joined(separator: "\n").trimmed)
            }
            if text.contains(hiddenMark) {
                // A boneyard inside the note: its text is not the note's.
                text = String(text.split(separator: "\n", omittingEmptySubsequences: false)
                    .map { $0.filter { $0 != hiddenMark }.trimmed }
                    .joined(separator: "\n").trimmed)
            }
            let note = Note(text: text,
                            range: documentOffset(line: lineIndex, open.lowerBound)
                                ..< documentOffset(line: closeLine, close.upperBound))
            for line in lineIndex...closeLine {
                notes[line].append(note)
            }

            lineIndex = closeLine
            searchStart = close.upperBound
        }

        return lines.indices.map { index in
            let content = lines[index].content
            var remainder = ""
            var position = content.startIndex
            for range in covered[index] {
                remainder += content[position..<range.lowerBound]
                position = range.upperBound
            }
            remainder += content[position...]
            remainder.removeAll { $0 == hiddenMark }
            return LineNotes(notes: notes[index], remainder: remainder,
                             touchesNote: !covered[index].isEmpty)
        }
    }

    /// Where the `]]` that closes a note opened at `start` on line `index`
    /// is: on the same line, or on a later line before any blank line.
    private static func closingBrackets(after start: String.Index, onLine index: Int,
                                        in lines: [Line]) -> (line: Int, range: Range<String.Index>)? {
        if let close = lines[index].content[start...].firstRange(of: "]]") {
            return (index, close)
        }
        for next in lines.indices.dropFirst(index + 1) {
            if lines[next].isBlank, !isKeptBlank(lines[next].visible) { return nil }
            if let close = lines[next].content.firstRange(of: "]]") { return (next, close) }
        }
        return nil
    }

    // MARK: - Title page

    /// Returns the index of the first line *after* the title-page block, or 0
    /// if the document doesn't begin with a title page. The title page is the
    /// run of lines from the start until the first blank line, and only counts
    /// if the very first line is a `key:` pair.
    private static func titlePageEndIndex(in lines: [Line]) -> Int {
        // Lines wholly in a boneyard above the title page don't count.
        guard let firstIndex = lines.firstIndex(where: { !($0.touchesBoneyard && $0.visible.trimmed.isEmpty) }),
              isTitlePageKey(String(lines[firstIndex].visible.trimmed))
        else { return 0 }

        var i = firstIndex
        while i < lines.count, !lines[i].isBlank {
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

    /// A line that starts with `INT`, `EXT`, `EST`, `INT./EXT` or `I/E`, with a
    /// blank line before and after it, as the spec says. A heading with a
    /// line straight below it is action until a blank line separates them;
    /// a leading `.` forces a heading without either blank line.
    private static func isSceneHeading(_ trimmed: String, prevEmpty: Bool, nextEmpty: Bool) -> Bool {
        prevEmpty && nextEmpty && hasSceneHeadingPrefix(trimmed)
    }

    /// Whether `trimmed` starts the way a scene heading does, whatever is
    /// around it.
    private static func hasSceneHeadingPrefix(_ trimmed: String) -> Bool {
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
    ///
    /// A line that starts like a scene heading is never a cue. With text
    /// straight below it, it is not a heading either, as the spec wants a
    /// blank line after a heading, but reading `INT. HOUSE - DAY` as a
    /// speaker would turn the action below it into dialogue.
    private static func isCharacterCue(_ trimmed: String, prevEmpty: Bool, nextEmpty: Bool) -> Bool {
        guard prevEmpty, !nextEmpty, !hasSceneHeadingPrefix(trimmed) else { return false }

        var core = trimmed
        if core.hasSuffix("^") { core.removeLast() }
        // Drop extensions in either bracket, e.g. "BOB (on the phone)" or
        // "BOB [V.O.]".
        core = String(removingCueExtensions(from: core).trimmed)

        guard core.contains(where: { $0.isLetter }) else { return false }
        return isAllUppercase(core)
    }

    // MARK: - Helpers

    /// `heading` without a scene number at its end, and the number without
    /// its `#`s.
    ///
    /// A scene number is wrapped in `#`s and ends the heading, as in
    /// `INT. HOUSE - DAY #1A#`. It is letters, digits, full stops and
    /// dashes, such as `1`, `1A`, `A1`, `I-1-A` or `1.`.
    static func splittingSceneNumber(from heading: Substring) -> (heading: Substring, number: String?) {
        guard let match = heading.wholeMatch(of: /(.*?)\s*#([A-Za-z0-9.\-]+)#/) else {
            return (heading, nil)
        }
        return (match.1, String(match.2))
    }

    /// `text` without cue extensions in either bracket — `(V.O.)`,
    /// `[CONT'D]`. Shared so that anything reading the speaker's name off a
    /// cue strips exactly what ``isCharacterCue`` ignores when deciding
    /// whether a line *is* a cue.
    static func removingCueExtensions(from text: some StringProtocol) -> String {
        String(text).replacing(/[(\[].*?[)\]]/, with: "")
    }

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
