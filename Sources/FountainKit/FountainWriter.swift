//
//  FountainWriter.swift
//  FountainKit
//
//  Turns elements back into Fountain text: the inverse of
//  `FountainParser.elements(from:)`.
//

/// Writes ``ParsedElement`` values as Fountain text.
///
/// The writer is for export, copy and paste, and test fixtures. It does not
/// reproduce a document as it was typed: an app that edits Fountain should
/// save the text the writer typed, and use the writer only to produce
/// Fountain from elements it holds.
///
/// ## Layout
///
/// Elements are separated by one blank line, except inside a dialogue block
/// (a character cue and the dialogue, parenthetical, lyric and note lines
/// under it), between consecutive lyrics outside one, and inside the title
/// page, where they are on consecutive lines. An action paragraph of several
/// lines is written as those lines.
///
/// A lyric or note can sit inside a speech or outside it. The writer follows
/// ``ParsedElement/isInDialogue``, so one that was outside the speech before
/// it is written after a blank line and stays outside. When the flag is
/// `nil`, an element straight after a speech joins it.
///
/// ## Forcing markers
///
/// Each element is first written plainly. The result is then parsed, and any
/// element read back as the wrong kind is written again with Fountain's
/// forcing marker for its kind: `@` for a character, `!` for action, `.` for
/// a scene heading, `>` for a transition. This repeats until every element
/// reads back correctly, so markers appear only where they are needed. Lyrics,
/// sections, synopses, centred text and page breaks always have their marker,
/// because it is their only form.
///
/// Dialogue, parentheticals, display cues and notes have no forcing marker in
/// Fountain. Text that cannot be read back as its kind, such as a dialogue
/// line that starts with `!`, is written as given.
///
/// For any `elements` that `FountainParser.elements(from:)` returned,
/// parsing the written text gives elements of the same kinds, text and
/// ``ParsedElement/isInDialogue``, and so the same speeches.
public enum FountainWriter {

    /// The Fountain text for `elements`, ending with a newline. Empty for no
    /// elements. ``FountainElement/empty`` elements are ignored.
    public static func write(_ elements: [ParsedElement]) -> String {
        let elements = elements.filter { $0.kind != .empty }
        guard !elements.isEmpty else { return "" }

        let separators = separators(for: elements)
        var forced = Array(repeating: false, count: elements.count)

        // Each pass forces at least one more element or stops, so this ends
        // after at most one pass per element.
        for _ in 0...elements.count {
            let (text, lineIndices) = render(elements, separators: separators, forced: forced)
            let misread = misreadElements(elements, in: text, lineIndices: lineIndices)
                .filter { !forced[$0] && hasForcingMarker(elements[$0].kind) }
            guard !misread.isEmpty else { return text }
            for index in misread { forced[index] = true }
        }
        return render(elements, separators: separators, forced: forced).text
    }

    // MARK: - Layout

    /// The text before each element after the first: a newline when the two
    /// belong on consecutive lines, a blank line otherwise.
    private static func separators(for elements: [ParsedElement]) -> [String] {
        var separators: [String] = [""]
        // Whether the previous element opened or continued a speech.
        var inDialogue = elements[0].kind == .character
        for (previous, element) in zip(elements, elements.dropFirst()) {
            let joinsSpeech = inDialogue
                && FountainParser.continuesSpeech(element.kind)
                && (element.isInDialogue ?? true)

            let consecutive: Bool
            switch (previous.kind, element.kind) {
            case _ where joinsSpeech:
                consecutive = true
            case (.titlePage, .titlePage):
                consecutive = true
            case (.lyric, .lyric):
                // Two lyrics outside any speech. After a speech's lyric, a
                // blank line keeps this one out of the speech.
                consecutive = !inDialogue
            default:
                consecutive = false
            }
            separators.append(consecutive ? "\n" : "\n\n")
            inDialogue = element.kind == .character || joinsSpeech
        }
        return separators
    }

    /// The whole document, and the indices of each element's lines in it.
    private static func render(_ elements: [ParsedElement], separators: [String],
                               forced: [Bool]) -> (text: String, lineIndices: [Range<Int>]) {
        var text = ""
        var lineIndices: [Range<Int>] = []
        var nextLine = 0
        for (index, element) in elements.enumerated() {
            let separator = separators[index]
            text += separator
            if separator == "\n\n" { nextLine += 1 }   // the blank line

            let lines = written(element, forced: forced[index])
            text += lines.joined(separator: "\n")
            lineIndices.append(nextLine..<(nextLine + lines.count))
            nextLine += lines.count
        }
        return (text + "\n", lineIndices)
    }

    /// The lines that write `element`.
    private static func written(_ element: ParsedElement, forced: Bool) -> [String] {
        let text = element.text
        switch element.kind {
        case .sceneHeading:
            return [forced ? "." + text : text]
        case .character:
            return [forced ? "@" + text : text]
        case .transition:
            return [forced ? "> " + text : text]
        case .action:
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
                .map(String.init)
            return forced ? lines.map { "!" + $0 } : lines
        case .lyric:
            return ["~" + text]
        case .section(let level):
            return [String(repeating: "#", count: max(1, level)) + " " + text]
        case .synopsis:
            return ["= " + text]
        case .centered:
            return ["> " + text + " <"]
        case .pageBreak:
            return ["==="]
        case .empty, .titlePage, .dialogue, .parenthetical, .cue, .note:
            return [text]
        }
    }

    // MARK: - Checking

    /// Whether Fountain has a marker that forces `kind`.
    private static func hasForcingMarker(_ kind: FountainElement) -> Bool {
        switch kind {
        case .sceneHeading, .character, .transition, .action: true
        default: false
        }
    }

    /// The indices of elements whose lines don't parse back as their kind.
    private static func misreadElements(_ elements: [ParsedElement], in text: String,
                                        lineIndices: [Range<Int>]) -> [Int] {
        let parsed = FountainParser.parse(text)
        return elements.indices.filter { index in
            lineIndices[index].contains { line in
                line >= parsed.count || parsed[line].element != elements[index].kind
            }
        }
    }
}
