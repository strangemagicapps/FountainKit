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

/// One Fountain element and its text.
///
/// The text is as written, without the markers that only say what kind of
/// element this is: the `@` that forces a character, `!` for action, `.` for
/// a scene heading, `>` for a transition, `~` for a lyric, the `#`s of a
/// section, the `=` of a synopsis and the `>…<` around centred text. A
/// scene heading's number is taken off too, into ``sceneNumber``, and a
/// character cue's dual-dialogue `^`, into ``isDualDialogue``. The
/// kind carries that information instead, and ``FountainWriter`` puts a
/// marker back only where the text would otherwise be read as something
/// else.
///
/// Text in a boneyard, `/* … */`, is left out: a line wholly inside one is
/// not an element, and the hidden part of any other line is not in its
/// text, so `Hello /* cut */ there.` has the text `Hello  there.`.
///
/// Everything else is kept exactly: emphasis, inline `[[notes]]`, a cue's
/// `(V.O.)` extension, and the brackets of a
/// parenthetical or display cue. A ``FountainElement/note`` line keeps its
/// `[[…]]`. Each line is trimmed of surrounding whitespace, so a line kept
/// blank with two spaces, inside a speech or a note, has empty text. Action
/// is the exception: as the spec says, it keeps its leading spaces and tabs,
/// so a writer can indent a line, and each leading tab becomes four spaces.
public struct ParsedElement: Equatable, Sendable {

    /// What kind of element this is.
    public let kind: FountainElement

    /// The element's text, as described on ``ParsedElement``. An action
    /// paragraph of several lines joins them with `"\n"`, and so does a
    /// ``FountainElement/note`` of several lines; every other element is a
    /// single line. Empty for a ``FountainElement/pageBreak``, and for a
    /// blank line kept inside a speech with two spaces, which is a
    /// ``FountainElement/dialogue``.
    ///
    /// A note that opens partway through a line and closes on a later one
    /// is split between elements: the line it opens on, any
    /// ``FountainElement/note`` lines wholly inside it, and the line it
    /// closes on. Its ``Note`` is in the ``notes`` of each of them.
    public let text: String

    /// UTF-16 offsets of the element's lines in the source, terminators
    /// included. `0..<0` for an element built by hand rather than parsed.
    /// For action merged across a boneyard, this covers the hidden lines too.
    public let range: Range<Int>

    /// The notes in the element's text, in order, each once. They stay in
    /// ``text`` too; this saves parsing them out again. A note that runs on
    /// into another element is in that element's notes as well, with the
    /// same whole range.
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

    /// A scene heading's number, such as `1A` for `INT. HOUSE - DAY #1A#`,
    /// without the `#`s. It is not in ``text``. `nil` for a heading without
    /// one and for every other kind.
    public let sceneNumber: String?

    /// Whether a character cue ends with `^`, which marks its speech as dual
    /// dialogue: spoken at the same time as the speech just before it. The
    /// `^` is not in ``text``. `false` for every other kind.
    public let isDualDialogue: Bool

    public init(kind: FountainElement, text: String,
                range: Range<Int> = 0..<0, notes: [Note] = [],
                isInDialogue: Bool? = nil, sceneNumber: String? = nil,
                isDualDialogue: Bool = false) {
        self.kind = kind
        self.text = text
        self.range = range
        self.notes = notes
        self.isInDialogue = isInDialogue
        self.sceneNumber = sceneNumber
        self.isDualDialogue = isDualDialogue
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
        var elements: [ParsedElement] = []
        var previousWasAction = false
        // Whether the next line can continue a speech: true after a cue and
        // after each line of a speech. The same rule `speeches(in:text:)` uses.
        var inSpeech = false

        for line in parsed {
            // A line wholly in a boneyard is read as though it weren't there:
            // it changes nothing, so action on either side is one paragraph.
            guard line.element != .boneyard else { continue }
            defer { previousWasAction = line.element == .action }
            // Whether the line starts inside a note that opened on an earlier line.
            let continuesNote = line.notes.contains { $0.range.lowerBound < line.range.lowerBound }
            let isInDialogue = inSpeech && continuesSpeech(line.element)
            inSpeech = line.element == .character || isInDialogue
            guard line.element != .empty else { continue }

            // Hidden text is never part of an element.
            let source = visibleText(of: line, in: text)[...]
            var lineText = removingKindMarker(from: source.trimmed, kind: line.element)
            if line.element == .action {
                lineText = actionIndentation(of: source) + lineText
            }

            // Action lines with no blank between them are one paragraph.
            if line.element == .action, previousWasAction, let last = elements.popLast() {
                elements.append(ParsedElement(kind: .action,
                                              text: last.text + "\n" + lineText,
                                              range: last.range.lowerBound..<line.range.upperBound,
                                              notes: merging(last.notes, line.notes),
                                              isInDialogue: false))
            } else if line.element == .note, continuesNote,
                      let last = elements.last, last.kind == .note {
                // The lines of one note over several lines are one element.
                elements.removeLast()
                elements.append(ParsedElement(kind: .note,
                                              text: last.text + "\n" + lineText,
                                              range: last.range.lowerBound..<line.range.upperBound,
                                              notes: merging(last.notes, line.notes),
                                              isInDialogue: last.isInDialogue))
            } else if line.element == .character {
                let (cue, isDual) = splittingDualDialogueCaret(from: lineText[...])
                elements.append(ParsedElement(kind: .character, text: String(cue),
                                              range: line.range, notes: line.notes,
                                              isInDialogue: isInDialogue, isDualDialogue: isDual))
            } else if line.element == .sceneHeading {
                let (heading, number) = splittingSceneNumber(from: lineText[...])
                elements.append(ParsedElement(kind: .sceneHeading, text: String(heading.trimmed),
                                              range: line.range, notes: line.notes,
                                              isInDialogue: isInDialogue, sceneNumber: number))
            } else {
                elements.append(ParsedElement(kind: line.element, text: lineText,
                                              range: line.range, notes: line.notes,
                                              isInDialogue: isInDialogue))
            }
        }
        return elements
    }

    /// The leading spaces and tabs of an action line, with each tab as four
    /// spaces, as the spec says.
    private static func actionIndentation(of line: Substring) -> String {
        line.prefix { $0 == " " || $0 == "\t" }
            .map { $0 == "\t" ? "    " : " " }
            .joined()
    }

    /// `first` followed by the notes of `second` that aren't in it already: a
    /// note over several lines is on each of them.
    private static func merging(_ first: [Note], _ second: [Note]) -> [Note] {
        first + second.filter { !first.contains($0) }
    }

    /// `trimmed` without the marker that says it is a `kind` element.
    private static func removingKindMarker(from trimmed: Substring,
                                           kind: FountainElement) -> String {
        var text = trimmed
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
        case .empty, .titlePage, .dialogue, .parenthetical, .cue, .note, .boneyard:
            break
        }
        return String(text.trimmed)
    }
}
