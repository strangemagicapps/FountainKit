//
//  SpeechTests.swift
//  FountainKitTests
//
//  Tests for grouping classified lines into speeches.
//

import Testing
@testable import FountainKit

struct SpeechTests {

    /// The speakers of every speech in `text`, in document order.
    private func speakers(_ text: String) -> [String] {
        FountainParser.speeches(from: text).map(\.speaker)
    }

    /// The text of each line of the speech at `index`, cue excluded.
    private func lines(_ text: String, speech index: Int) -> [String] {
        FountainParser.speeches(from: text)[index].lines.map {
            String(text[utf16: $0.range].trimmed)
        }
    }

    @Test("A cue and the dialogue under it are one speech")
    func groupsACue() {
        let text = """
        INT. KITCHEN - DAY

        HEDDA
        Is there tea?
        There is never any tea.

        """
        let speeches = FountainParser.speeches(from: text)
        #expect(speeches.count == 1)
        #expect(speeches[0].speaker == "HEDDA")
        #expect(lines(text, speech: 0) == ["Is there tea?", "There is never any tea."])
    }

    @Test("A blank line ends the speech")
    func blankLineCloses() {
        let text = """
        HEDDA
        Is there tea?

        She pours it anyway.

        """
        let speeches = FountainParser.speeches(from: text)
        #expect(speeches.count == 1)
        #expect(lines(text, speech: 0) == ["Is there tea?"],
                "the action line after the blank belongs to nobody")
    }

    @Test("Parentheticals stay with the speech but are not spoken")
    func parentheticalsBelongButAreNotSpoken() {
        let text = """
        HEDDA
        (drily)
        Is there tea?

        """
        let speech = FountainParser.speeches(from: text)[0]
        #expect(speech.lines.count == 2)
        #expect(speech.spokenLines.count == 1,
                "a performance note is not something the audience hears")
    }

    @Test("A parenthetical mid-speech does not split the speech")
    func parentheticalMidSpeech() {
        // Fountain allows a parenthetical anywhere inside a dialogue block, not
        // only straight after the cue. It is a beat, not a new speaker, so the
        // lines either side of it stay one speech.
        let text = """
        HEDDA
        Is there tea?
        (she pauses)
        There is never any tea.

        """
        let speeches = FountainParser.speeches(from: text)
        #expect(speeches.count == 1, "a beat must not start a second speech")
        #expect(speeches[0].lines.count == 3)
        #expect(speeches[0].spokenLines.count == 2)
        #expect(lines(text, speech: 0)
                == ["Is there tea?", "(she pauses)", "There is never any tea."])
    }

    @Test("A line spoken after a sung one is still the same speech")
    func dialogueAfterALyricStaysInTheSpeech() {
        let text = """
        HEDDA
        ~I sing
        Then I speak.
        """
        #expect(speakers(text) == ["HEDDA"])
        #expect(lines(text, speech: 0) == ["~I sing", "Then I speak."])
    }

    @Test("Two spaces keep a blank line inside a speech")
    func keptBlankLineStaysInTheSpeech() {
        let text = "HEDDA\nIs there tea?\n  \nThere is never any tea.\n"
        let speeches = FountainParser.speeches(from: text)
        #expect(speeches.count == 1)
        #expect(lines(text, speech: 0) == ["Is there tea?", "", "There is never any tea."])
        #expect(speeches[0].spokenLines.count == 3, "the kept blank is a dialogue line")
    }

    @Test("A note over several lines stays in the speech")
    func noteOverSeveralLinesStaysInTheSpeech() {
        let text = "HEDDA\nIs there tea?\n[[a note\nover two lines]]\nThere is never any tea.\n"
        #expect(lines(text, speech: 0)
                == ["Is there tea?", "[[a note", "over two lines]]", "There is never any tea."])
    }

    @Test("A sung line belongs to whoever sings it")
    func lyricsBelongToTheSpeech() {
        // Lyric is surtitled and spoken aloud, so leaving it out would give a
        // song no speaker.
        let text = """
        HEDDA
        ~I shall burn the manuscript

        """
        let speech = FountainParser.speeches(from: text)[0]
        #expect(speech.speaker == "HEDDA")
        #expect(speech.spokenLines.count == 1)
    }

    @Test("Consecutive speeches are separate, in document order")
    func consecutiveSpeeches() {
        let text = """
        HEDDA
        Is there tea?

        BRACK
        There is never any tea.

        HEDDA
        Then I shall burn something.

        """
        #expect(speakers(text) == ["HEDDA", "BRACK", "HEDDA"])
    }

    @Test("Markup is stripped from the speaker's name")
    func speakerNameIsClean() {
        let text = """
        HEDDA (CONT'D)
        Is there tea?

        @mr brack ^
        There is never any tea.

        BRACK (V.O.)
        Nor coffee.

        """
        #expect(speakers(text) == ["HEDDA", "mr brack", "BRACK"],
                "the forcing @, the dual-dialogue ^ and (extensions) are markup, not name")
    }

    @Test("A caret on the cue marks a speech as dual dialogue")
    func dualDialogue() {
        let text = """
        BRACK
        Me too.

        HEDDA (V.O.) ^
        And me.
        """
        let speeches = FountainParser.speeches(from: text)
        #expect(speeches.map(\.isDualDialogue) == [false, true])
        #expect(speeches.map(\.speaker) == ["BRACK", "HEDDA"])
    }

    @Test("A boneyard inside a speech is left out of it, and doesn't end it")
    func boneyardInsideASpeech() {
        let text = "HEDDA /* was LOVBORG */\nIs there tea?\n/*\nBRACK\nNo.\n*/\nThere is never any tea.\n"
        let speeches = FountainParser.speeches(from: text)
        #expect(speeches.map(\.speaker) == ["HEDDA"])
        #expect(lines(text, speech: 0) == ["Is there tea?", "There is never any tea."])
    }

    @Test("A cue with nothing under it is still a speech")
    func cueWithoutDialogue() {
        // Mid-typing: the writer has named a speaker and not yet written the
        // line. It is a speech that exists, and treating it as nothing would
        // make identity appear only once the dialogue does.
        let text = "@HEDDA\n"
        let speeches = FountainParser.speeches(from: text)
        #expect(speeches.count == 1)
        #expect(speeches[0].speaker == "HEDDA")
        #expect(speeches[0].lines.isEmpty)
        #expect(speeches[0].range == speeches[0].cue.range)
    }

    @Test("The range spans the cue through the last line")
    func rangeSpansTheWholeSpeech() {
        let text = """
        HEDDA
        Is there tea?
        There is never any tea.

        """
        let speech = FountainParser.speeches(from: text)[0]
        #expect(speech.range.lowerBound == speech.cue.range.lowerBound)
        #expect(speech.range.upperBound == speech.lines.last?.range.upperBound)
        #expect(speech.range.contains(speech.lines[0].range.lowerBound))
    }

    @Test("A display cue between speeches belongs to neither")
    func displayCueIsOutsideSpeeches() throws {
        // `(THUNDER)` has no speaker. It sits between speeches, not inside
        // one, so a caption can never mix it with dialogue.
        let text = """
        HEDDA
        Is there tea?

        (THUNDER)

        BRACK
        There is never any tea.

        """
        let parsed = FountainParser.parse(text)
        let speeches = FountainParser.speeches(in: parsed, text: text)
        #expect(speakers(text) == ["HEDDA", "BRACK"])

        let cue = try #require(parsed.first { $0.element == .cue })
        #expect(speeches.allSatisfy { !$0.range.overlaps(cue.range) },
                "no speech's range reaches the cue")
        #expect(speeches.allSatisfy { !$0.lines.contains(cue) })
    }

    @Test("A bracketed line with no blank line before it stays in the speech")
    func bracketedLineInsideDialogueIsNotACue() throws {
        // The same text straight after dialogue is a beat in the speech
        // (a parenthetical), not a standalone cue.
        let text = """
        HEDDA
        Is there tea?
        (THUNDER)

        """
        let speech = try #require(FountainParser.speeches(from: text).first)
        #expect(speech.lines.map(\.element) == [.dialogue, .parenthetical])
    }

    @Test("A script with no dialogue has no speeches")
    func noSpeeches() {
        let text = """
        INT. KITCHEN - DAY

        She pours the tea.

        """
        #expect(FountainParser.speeches(from: text).isEmpty)
        #expect(FountainParser.speeches(from: "").isEmpty)
    }

    @Test("Title-page keys are never mistaken for speakers")
    func titlePageIsNotASpeech() {
        let text = """
        Title: Hedda Gabler
        Author: Ibsen

        HEDDA
        Is there tea?

        """
        #expect(speakers(text) == ["HEDDA"])
    }

    @Test("Grouping an existing parse gives the same answer as parsing afresh")
    func groupingAnExistingParse() {
        // The two-pass overload exists so a caller wanting both the line
        // classification and the grouping doesn't parse the document twice.
        let text = """
        HEDDA
        Is there tea?

        BRACK
        No.

        """
        let parsed = FountainParser.parse(text)
        #expect(FountainParser.speeches(in: parsed, text: text)
                == FountainParser.speeches(from: text))
    }
}

/// Square brackets read as parenthetical markers alongside round ones, which
/// theatre scripts use interchangeably — and Fountain's `[[note]]`, which must
/// not be mistaken for either.
struct BracketTests {

    private func elements(_ text: String) -> [FountainElement] {
        FountainParser.parse(text).map(\.element)
    }

    @Test("A square-bracketed beat inside a speech is a parenthetical")
    func squareBracketBeat() {
        let text = """
        HEDDA
        Is there tea?
        [she pauses]
        There is never any tea.

        """
        let speech = FountainParser.speeches(from: text)[0]
        #expect(speech.lines.map(\.element) == [.dialogue, .parenthetical, .dialogue])
        #expect(speech.spokenLines.count == 2, "a beat is not spoken")
    }

    @Test("A square-bracketed line outside dialogue is a display cue")
    func squareBracketCue() {
        let text = """
        INT. KITCHEN - DAY

        [THUNDER]

        """
        #expect(elements(text).contains(.cue))
    }

    @Test("A note is never a cue")
    func notesAreNotCues() {
        // `[[...]]` is Fountain's note syntax — a message to a collaborator,
        // never performed, never printed. Reading one as a cue would surtitle
        // the writer's private note.
        let text = """
        INT. KITCHEN - DAY

        [[check this line with the director]]

        """
        #expect(!elements(text).contains(.cue))
    }

    @Test("A note inside a speech is a note, not a parenthetical")
    func notesInsideASpeech() {
        let text = """
        HEDDA
        Is there tea?
        [[is this too arch?]]

        """
        let speech = FountainParser.speeches(from: text)[0]
        #expect(speech.lines.map(\.element) == [.dialogue, .note])
        #expect(speech.spokenLines.count == 1, "a note is never spoken")
    }

    @Test("A note between two lines keeps its place in the speech")
    func noteBetweenLinesStaysInTheSpeech() {
        // A caption hint written between two lines must be read in context,
        // so it must neither end the speech nor be surtitled.
        let text = """
        HEDDA
        Is there tea?
        [[caption: break]]
        There is never any tea.

        """
        let speeches = FountainParser.speeches(from: text)
        #expect(speeches.count == 1)
        #expect(speeches[0].lines.map(\.element) == [.dialogue, .note, .dialogue])
        #expect(speeches[0].lines[1].notes.map(\.text) == ["caption: break"])
        #expect(speeches[0].spokenLines.count == 2)
    }

    @Test("A cue extension in square brackets is markup, not name")
    func squareBracketExtension() {
        let text = """
        HEDDA [V.O.]
        Is there tea?

        """
        #expect(FountainParser.speeches(from: text)[0].speaker == "HEDDA")
    }
}
