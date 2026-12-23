//
//  FountainParserTests.swift
//  FountainKitTests
//
//  Unit tests for the Fountain line classifier.
//

import Testing
@testable import FountainKit

struct FountainParserTests {

    /// Classify `text` and return the element of each line, in order.
    private func elements(_ text: String) -> [FountainElement] {
        FountainParser.parse(text).map(\.element)
    }

    @Test func emptyDocumentYieldsNoLines() {
        #expect(FountainParser.parse("").isEmpty)
    }

    @Test func sceneHeadingsAreRecognised() {
        let text = """
        INT. HOUSE - DAY

        EXT. GARDEN - NIGHT
        """
        #expect(elements(text) == [.sceneHeading, .empty, .sceneHeading])
    }

    @Test func aSceneHeadingNeedsABlankLineAfter() {
        // The spec wants a blank line before and after a heading. With text
        // straight below it, the line is action.
        let text = """
        INT. HOUSE - DAY
        Mary enters.
        """
        #expect(elements(text) == [.action, .action])
    }

    @Test func namesThatStartLikeAHeadingAreStillCues() {
        // Only the heading prefixes themselves are excluded from cues.
        for name in ["ESTELLE", "INTERPRETER", "EXTRA"] {
            #expect(elements("\(name)\nHello.") == [.character, .dialogue], "\(name)")
        }
    }

    @Test func aSceneHeadingAtTheEndOfTheDocumentIsAHeading() {
        #expect(elements("Action.\n\nINT. HOUSE - DAY") == [.action, .empty, .sceneHeading])
        #expect(elements("Action.\n\nINT. HOUSE - DAY\n") == [.action, .empty, .sceneHeading],
                "a final line break doesn't start another line")
    }

    @Test func aNoteBelowASceneHeadingIsNotABlankLine() {
        #expect(elements("INT. HOUSE - DAY\n[[which house?]]") == [.action, .note])
    }

    @Test func aForcedSceneHeadingNeedsNoBlankLines() {
        let text = """
        Mary leaves.
        .THE GARDEN
        She sits.
        """
        #expect(elements(text) == [.action, .sceneHeading, .action])
    }

    @Test func forcedSceneHeadingWithLeadingPeriod() {
        // A single leading period forces a heading; an ellipsis does not.
        #expect(elements(".A QUIET ROOM") == [.sceneHeading])
        #expect(elements("...and then silence") == [.action])
    }

    @Test func characterDialogueAndParenthetical() {
        let text = """
        INT. HOUSE - DAY

        MARY
        (whispering)
        Are you there?

        Action resumes here.
        """
        #expect(elements(text) == [
            .sceneHeading,
            .empty,
            .character,
            .parenthetical,
            .dialogue,
            .empty,
            .action,
        ])
    }

    @Test func standaloneParentheticalIsACue() {
        // A wholly-parenthetical line outside dialogue is a display cue, not action.
        #expect(elements("(THUNDER)") == [.cue])
    }

    @Test func cueBetweenDialogueBlocksResetsDialogueState() {
        let text = """
        MARY
        Hi.

        (THUNDER)

        BOB
        What was that?
        """
        #expect(elements(text) == [
            .character,
            .dialogue,
            .empty,
            .cue,
            .empty,
            .character,
            .dialogue,
        ])
    }

    @Test func parentheticalInsideDialogueStaysParenthetical() {
        // Regression: an in-dialogue parenthetical is not reclassified as a cue.
        let text = """
        MARY
        (whispering)
        Are you there?
        """
        #expect(elements(text) == [.character, .parenthetical, .dialogue])
    }

    @Test func uppercaseLineWithoutFollowingDialogueIsAction() {
        // A blank line after means it is not a character cue.
        let text = """
        THE END

        """
        #expect(elements(text).first == .action)
    }

    @Test func forcedCharacterPreservesCase() {
        let text = """
        @McAvoy
        Hello.
        """
        #expect(elements(text) == [.character, .dialogue])
    }

    @Test func transitionsAutoAndForced() {
        let auto = """
        Some action.

        CUT TO:

        INT. NEXT - DAY
        """
        #expect(elements(auto) == [.action, .empty, .transition, .empty, .sceneHeading])

        #expect(elements("> Burn to white.") == [.transition])
    }

    @Test func centeredText() {
        #expect(elements(">THE END<") == [.centered])
    }

    @Test func structuralElements() {
        #expect(elements("# Act One") == [.section(level: 1)])
        #expect(elements("## Sequence") == [.section(level: 2)])
        #expect(elements("= A short synopsis") == [.synopsis])
        #expect(elements("===") == [.pageBreak])
        #expect(elements("~Singing in the rain") == [.lyric])
    }

    @Test func titlePageBlock() {
        let text = """
        Title: Big Fish
        Credit: Written by
        Author: John August

        INT. HOUSE - DAY
        """
        #expect(elements(text) == [
            .titlePage, .titlePage, .titlePage, .empty, .sceneHeading,
        ])
    }

    @Test func titlePageAfterByteOrderMark() {
        let text = "\u{FEFF}Title: Macbeth\n\nThunder."
        let lines = FountainParser.parse(text)
        #expect(lines.map(\.element) == [.titlePage, .empty, .action])
        // Ranges still count the mark, so they cut the original text.
        #expect(lines.map(\.range) == [0..<16, 16..<17, 17..<25])
    }

    @Test func byteOrderMarkDoesNotChangeTheFirstLine() {
        #expect(elements("\u{FEFF}INT. HOUSE - DAY") == [.sceneHeading])
        #expect(elements("\u{FEFF}# Act One") == [.section(level: 1)])
        #expect(FountainParser.outline(from: "\u{FEFF}# Act One").map(\.title) == ["Act One"])
    }

    @Test func documentWithoutTitlePageDoesNotMisclassifyFirstLine() {
        // First line is a scene heading, not a title-page key.
        let text = "INT. HOUSE - DAY"
        #expect(elements(text) == [.sceneHeading])
    }

    @Test func dualDialogueCaretStillCharacter() {
        let text = """
        BOB ^
        Me too.
        """
        #expect(elements(text) == [.character, .dialogue])
    }

    @Test func characterWithExtension() {
        let text = """
        SARAH (V.O.)
        Once upon a time.
        """
        #expect(elements(text) == [.character, .dialogue])
    }

    // MARK: - Square brackets

    @Test func squareBracketLineOutsideDialogueIsACue() {
        #expect(elements("[THUNDER]") == [.cue])
    }

    @Test func squareBracketLineInsideDialogueIsAParenthetical() {
        let text = """
        MARY
        Are you there?
        [THUNDER]
        Hello?
        """
        #expect(elements(text) == [.character, .dialogue, .parenthetical, .dialogue])
    }

    @Test("A cue extension in square brackets is markup, not name",
          arguments: ["BOB [V.O.]", "BOB [on the phone]", "BOB [CONT'D] ^"])
    func characterWithSquareBracketExtension(cue: String) {
        // A lowercase extension is the case that needs the shared pattern:
        // an all-caps one like `[V.O.]` is uppercase with or without it.
        let text = """
        \(cue)
        Hello.
        """
        #expect(elements(text) == [.character, .dialogue])
    }

    @Test func noteOutsideDialogueIsNotACue() {
        // `[[...]]` is a Fountain note: a message to a collaborator that is
        // never performed, so it must never be surtitled as a cue.
        #expect(elements("[[a note]]") == [.note])
    }

    @Test func noteInsideDialogueIsNotAParenthetical() {
        let text = """
        MARY
        Are you there?
        [[a note]]
        """
        #expect(elements(text) == [.character, .dialogue, .note])
    }

    // MARK: - Notes

    /// The source text each note's range covers, so a test can check the
    /// range as well as the text without hand-counting UTF-16 offsets.
    private func noteSources(_ line: ParsedLine, in text: String) -> [String] {
        line.notes.map { String(text[utf16: $0.range]) }
    }

    @Test func noteOnItsOwnLine() throws {
        let text = "[[ check this with the director ]]\n"
        let line = try #require(FountainParser.parse(text).first)
        #expect(line.element == .note)
        #expect(line.notes.map(\.text) == ["check this with the director"],
                "the text is trimmed inside the brackets")
        #expect(noteSources(line, in: text) == ["[[ check this with the director ]]"])
    }

    @Test func noteBetweenDialogueLinesKeepsTheDialogueBlock() {
        // A note does not end a dialogue block the way a blank line does, so
        // the line after it is still dialogue.
        let text = """
        MARY
        Are you there?
        [[caption: break]]
        Hello?
        """
        let parsed = FountainParser.parse(text)
        #expect(parsed.map(\.element) == [.character, .dialogue, .note, .dialogue])
        #expect(parsed[2].notes.map(\.text) == ["caption: break"])
    }

    @Test func inlineNoteLeavesTheLineItsElement() {
        let text = """
        MARY
        Hello. [[caption: "Hi."]]
        """
        let parsed = FountainParser.parse(text)
        #expect(parsed.map(\.element) == [.character, .dialogue])
        #expect(parsed[0].notes.isEmpty)
        #expect(parsed[1].notes.map(\.text) == [#"caption: "Hi.""#])
        #expect(noteSources(parsed[1], in: text) == [#"[[caption: "Hi."]]"#])
    }

    @Test func severalNotesOnOneLine() throws {
        let text = "[[one]] [[two]]"
        let line = try #require(FountainParser.parse(text).first)
        #expect(line.element == .note)
        #expect(line.notes.map(\.text) == ["one", "two"])
    }

    @Test("An inline note never changes how its line is classified",
          arguments: [
            ("INT. HOUSE - DAY [[which house?]]", FountainElement.sceneHeading),
            ("[[todo]] (THUNDER)", .cue),
            ("A kettle boils. [[louder]]", .action),
          ])
    func inlineNoteIsInvisibleToClassification(line: String, expected: FountainElement) {
        #expect(elements(line) == [expected])
    }

    @Test func characterCueWithLowercaseInlineNote() {
        // Without notes stripped first, the lowercase note text would make the
        // cue fail the all-uppercase test.
        let text = """
        HEDDA [[check the spelling]]
        Is there tea?
        """
        #expect(elements(text) == [.character, .dialogue])
    }

    @Test func noteRangeCountsUTF16() throws {
        // An emoji is two UTF-16 units; the range must still land on the note.
        let text = "🫖 Tea. [[hot]]"
        let line = try #require(FountainParser.parse(text).first)
        #expect(noteSources(line, in: text) == ["[[hot]]"])
    }

    @Test func unclosedNoteIsOrdinaryText() throws {
        // While a note is being typed, its line reads as whatever it was, and
        // it carries no note.
        let line = try #require(FountainParser.parse("A kettle [[boils").first)
        #expect(line.element == .action)
        #expect(line.notes.isEmpty)
    }

    @Test func noteOverSeveralLines() throws {
        let text = "[[A note\nthat continues]]\n"
        let parsed = FountainParser.parse(text)
        #expect(parsed.map(\.element) == [.note, .note])
        #expect(parsed[0].notes.map(\.text) == ["A note\nthat continues"])
        #expect(noteSources(parsed[0], in: text) == ["[[A note\nthat continues]]"])
        #expect(parsed[1].notes == parsed[0].notes, "a note is on every line it touches")
    }

    @Test func twoSpacesKeepABlankLineInANote() throws {
        let text = "[[First\n  \nthird]]\nAction."
        let parsed = FountainParser.parse(text)
        #expect(parsed.map(\.element) == [.note, .note, .note, .action])
        #expect(parsed[0].notes.map(\.text) == ["First\n\nthird"])
    }

    @Test func aBlankLineEndsAnUnclosedNote() {
        // While a note is being typed, nothing below the paragraph changes,
        // and the paragraph changes only once `]]` is typed before a blank line.
        let text = "[[A note being typed\nAction.\n\nMore action.]]"
        let parsed = FountainParser.parse(text)
        #expect(parsed.map(\.element) == [.action, .action, .empty, .action])
        #expect(parsed.allSatisfy { $0.notes.isEmpty })
    }

    @Test func noteOpeningAndClosingPartwayThroughLines() {
        let text = "HEDDA\nIs there tea? [[check\n  \nthis]] There is never any tea.\n"
        let parsed = FountainParser.parse(text)
        #expect(parsed.map(\.element) == [.character, .dialogue, .note, .dialogue])
        #expect(noteSources(parsed[1], in: text) == ["[[check\n  \nthis]]"])
        #expect(parsed[1].notes.map(\.text) == ["check\n\nthis"])
        #expect(parsed[2].notes == parsed[1].notes)
        #expect(parsed[3].notes == parsed[1].notes)
    }

    @Test func aLinesNotesCanBeStrippedFromItAlone() {
        // A host that captions each line must be able to remove the notes
        // using only that line's notes, clamped to the line.
        let text = "HEDDA\nIs there tea? [[check\nwith props]] There is never any tea.\n"
        let parsed = FountainParser.parse(text)
        func withoutNotes(_ line: ParsedLine) -> String {
            var kept = text[utf16: line.range]
            for note in line.notes.reversed() {
                let start = max(note.range.lowerBound, line.range.lowerBound) - line.range.lowerBound
                let end = min(note.range.upperBound, line.range.upperBound) - line.range.lowerBound
                let utf16 = kept.utf16
                let from = utf16.index(utf16.startIndex, offsetBy: start)
                let to = utf16.index(utf16.startIndex, offsetBy: end)
                kept.removeSubrange(from..<to)
            }
            return String(kept.trimmed)
        }
        #expect(withoutNotes(parsed[1]) == "Is there tea?")
        #expect(withoutNotes(parsed[2]) == "There is never any tea.")
    }

    @Test func noteOverSeveralLinesWithCRLF() {
        let text = "[[A note\r\nthat continues]]\r\nAction.\r\n"
        let parsed = FountainParser.parse(text)
        #expect(parsed.map(\.element) == [.note, .note, .action])
        #expect(parsed[0].notes.map(\.text) == ["A note\nthat continues"])
        #expect(noteSources(parsed[0], in: text) == ["[[A note\r\nthat continues]]"])
    }

    @Test func aLineAfterANoteOverSeveralLinesIsNotAfterABlankLine() {
        // A note line is not blank, so the heading below needs its own blank line.
        #expect(elements("[[a\nb]]\nINT. HOUSE - DAY") == [.note, .note, .action])
    }

    // MARK: - Dialogue continuity

    @Test func twoSpacesKeepABlankLineInDialogue() {
        let text = "HEDDA\nIs there tea?\n  \nThere is never any tea.\n"
        #expect(elements(text) == [.character, .dialogue, .dialogue, .dialogue])
    }

    @Test func onlyExactlyTwoSpacesKeepTheSpeechGoing() {
        // A stray space, a tab or three spaces on a separating line still end
        // the speech, as an empty line does.
        for blank in [" ", "\t", "   ", ""] {
            let text = "HEDDA\nIs there tea?\n\(blank)\nThere is never any tea.\n"
            #expect(elements(text) == [.character, .dialogue, .empty, .action],
                    "\(blank.debugDescription)")
        }
    }

    @Test func twoSpacesOutsideDialogueAreABlankLine() {
        #expect(elements("Action.\n  \nMore action.") == [.action, .empty, .action])
    }

    @Test func aLineAfterAKeptBlankIsNotAfterABlankLine() {
        // A scene heading or transition needs a blank line before it. A kept
        // blank isn't one, so these stay dialogue.
        let text = "HEDDA\nWhere?\n  \nInt. the kitchen, I mean.\n  \nCUT TO:\n\nAction."
        #expect(elements(text) == [.character, .dialogue, .dialogue, .dialogue,
                                   .dialogue, .dialogue, .empty, .action])
    }

    @Test func lyricsKeepTheDialogueBlockGoing() {
        let text = """
        HEDDA
        ~I sing
        Then I speak.
        """
        #expect(elements(text) == [.character, .lyric, .dialogue])
    }

    @Test func aLyricOutsideDialogueDoesNotStartOne() {
        let text = """
        ~I sing
        Then I speak.
        """
        #expect(elements(text) == [.lyric, .action])
    }

    @Test func onlyDialogueAndLyricsAreSpokenAloud() {
        let spoken: [FountainElement] = [.dialogue, .lyric]
        let silent: [FountainElement] = [
            .empty, .titlePage, .sceneHeading, .action, .character,
            .parenthetical, .cue, .transition, .centered, .section(level: 1),
            .synopsis, .pageBreak, .note,
        ]
        let allSpoken = spoken.allSatisfy { $0.isSpokenAloud }
        let noneSilent = silent.contains { $0.isSpokenAloud }
        #expect(allSpoken)
        #expect(noneSilent == false)
    }

    @Test func dialogueLyricsAndCuesAreSurtitled() {
        // Surtitled is a superset of spoken aloud: it also includes display cues.
        let surtitled: [FountainElement] = [.dialogue, .lyric, .cue]
        let notSurtitled: [FountainElement] = [
            .empty, .titlePage, .sceneHeading, .action, .character,
            .parenthetical, .transition, .centered, .section(level: 1),
            .synopsis, .pageBreak, .note,
        ]
        #expect(surtitled.allSatisfy { $0.isSurtitled })
        #expect(notSurtitled.contains { $0.isSurtitled } == false)
    }

    @Test func displayNameLabelsEveryElementExceptEmpty() {
        #expect(FountainElement.empty.displayName == nil)

        let labelled: [(FountainElement, String)] = [
            (.titlePage, "Title"),
            (.note, "Note"),
            (.sceneHeading, "Scene"),
            (.action, "Action"),
            (.character, "Character"),
            (.dialogue, "Dialogue"),
            (.parenthetical, "Parenthetical"),
            (.cue, "Cue"),
            (.transition, "Transition"),
            (.centered, "Centered"),
            (.lyric, "Lyric"),
            (.section(level: 1), "Section"),
            (.section(level: 3), "Section"),
            (.synopsis, "Synopsis"),
            (.pageBreak, "Page Break"),
        ]
        for (element, name) in labelled {
            #expect(element.displayName == name)
        }

        // The gutter measures the widest label to size itself; keep that
        // assumption (Parenthetical) honest.
        let widest = labelled.map(\.1).max { $0.count < $1.count }
        #expect(widest == "Parenthetical")
    }
}
