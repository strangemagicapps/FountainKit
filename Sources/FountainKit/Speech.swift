//
//  Speech.swift
//  FountainKit
//
//  Grouping classified lines into speeches: a character cue and the lines
//  spoken under it.
//
//  The parser already knows where a speech begins and ends — a character cue
//  opens one, a blank line closes it (a line of two spaces is kept in the
//  speech instead, as the spec says) — but it only ever reported that as a
//  per-line classification, so every caller had to rediscover the grouping,
//  and a caller that kept only the spoken lines lost the cue and with it the
//  speaker's name. Emitting the grouping here means one definition of "a
//  speech" for anything that captions, labels, or identifies performed speech.
//
//  No syntax changes. This reads the same plain text and stays a pure function
//  of it.
//


/// A character cue and the lines spoken under it.
public struct Speech: Equatable, Sendable {

    /// The cue line that opens the speech.
    public let cue: ParsedLine

    /// The speaker's name, as written but without Fountain's markup: the
    /// forcing `@`, the dual-dialogue `^`, and any `(V.O.)` or `[V.O.]`
    /// extension.
    public let speaker: String

    /// Whether the cue ends with `^`, which marks this speech as dual
    /// dialogue: spoken at the same time as the speech just before it, and
    /// printed beside it. The pair is that speech and this one.
    public let isDualDialogue: Bool

    /// The dialogue, parenthetical, lyric and note lines under the cue, in
    /// document order. Empty for a cue that has nothing under it yet. Lines
    /// wholly in a boneyard are left out, and don't end the speech. A line
    /// partly in one has its hidden parts on ``ParsedLine/boneyardRanges``.
    ///
    /// A blank line kept in the speech with two spaces is a dialogue line
    /// whose text is only those spaces.
    public let lines: [ParsedLine]

    /// UTF-16 offsets spanning the cue through the end of the last line,
    /// terminator included — the extent of the whole speech in the text.
    /// This covers any boneyard inside the speech too.
    public var range: Range<Int> {
        cue.range.lowerBound..<(lines.last?.range.upperBound ?? cue.range.upperBound)
    }

    /// Just the lines an audience hears: dialogue and sung lyric, without the
    /// parentheticals that are performance notes rather than speech, or the
    /// Fountain notes that are never performed at all.
    ///
    /// This includes any blank line kept in the speech with two spaces, which
    /// is dialogue with no text. A caller that captions each line may want to
    /// skip it, or read it as a break.
    public var spokenLines: [ParsedLine] {
        lines.filter(\.element.isSpokenAloud)
    }

    public init(cue: ParsedLine, speaker: String, lines: [ParsedLine],
                isDualDialogue: Bool = false) {
        self.cue = cue
        self.speaker = speaker
        self.lines = lines
        self.isDualDialogue = isDualDialogue
    }
}

public extension FountainParser {

    /// Every speech in `text`, in document order.
    static func speeches(from text: String) -> [Speech] {
        speeches(in: parse(text), text: text)
    }

    /// Every speech among already-classified lines, in document order.
    ///
    /// Takes the parse rather than redoing it, because callers that want both
    /// the line classification and the grouping shouldn't pay for two passes
    /// over the document on every keystroke.
    static func speeches(in parsed: [ParsedLine], text: String) -> [Speech] {
        var speeches: [Speech] = []
        var index = parsed.startIndex

        while index < parsed.endIndex {
            guard parsed[index].element == .character else {
                index += 1
                continue
            }

            let cue = parsed[index]
            index += 1

            var lines: [ParsedLine] = []
            while index < parsed.endIndex {
                let line = parsed[index]
                if line.element == .boneyard {
                    // Hidden: neither part of the speech nor the end of it.
                    index += 1
                    continue
                }
                guard continuesSpeech(line.element) else { break }
                lines.append(line)
                index += 1
            }

            let cueText = visibleText(of: cue, in: text)[...].trimmed
            speeches.append(Speech(cue: cue,
                                   speaker: speakerName(fromCue: cueText),
                                   lines: lines,
                                   isDualDialogue: splittingDualDialogueCaret(from: cueText).isDual))
        }

        return speeches
    }

    /// Whether a line continues the speech opened by a cue.
    ///
    /// Lyric is in alongside dialogue: a sung line is speech the audience hears
    /// and is surtitled, so leaving it out would give a song no speaker. A note
    /// line stays in too, so a note written between two lines keeps its place
    /// in the speech it annotates.
    /// Everything else — a blank line, an action line, the next cue — ends the
    /// speech, which is the parser's own rule for leaving a dialogue block.
    ///
    /// A standalone display cue such as `(THUNDER)` is never part of a speech.
    /// The parser only classifies a line as ``FountainElement/cue`` outside a
    /// dialogue block, so it cannot follow a speech's lines without a blank
    /// line between them; and it has no speaker, so a caption must not fold
    /// it into the speech before or after.
    static func continuesSpeech(_ element: FountainElement) -> Bool {
        switch element {
        case .dialogue, .parenthetical, .lyric, .note: true
        default: false
        }
    }

    /// `cue`, a trimmed character cue, without the `^` that ends a dual
    /// dialogue cue, and whether it had one.
    static func splittingDualDialogueCaret(from cue: Substring) -> (cue: Substring, isDual: Bool) {
        guard cue.hasSuffix("^") else { return (cue, false) }
        return (cue.dropLast().trimmed, true)
    }

    /// The speaker's name from a character-cue line.
    ///
    /// Strips what is markup rather than name: the `@` that forces a cue, the
    /// `^` that marks dual dialogue, and extensions like `(V.O.)` or `[CONT'D]`
    /// — the same things `isCharacterCue` already ignores when deciding whether
    /// a line *is* a cue, so the two can't disagree about what the name is.
    private static func speakerName(fromCue cue: Substring) -> String {
        var name = cue
        if name.hasPrefix("@") { name.removeFirst() }
        if name.hasSuffix("^") { name.removeLast() }
        return String(FountainParser.removingCueExtensions(from: name).trimmed)
    }
}
