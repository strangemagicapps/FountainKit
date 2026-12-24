//
//  FountainWriterTests.swift
//  FountainKitTests
//
//  Elements with their text, and writing them back as Fountain: round trips
//  over the fixtures in `Fixtures/`, and the writer's layout and forcing
//  markers.
//

import Foundation
import Testing
@testable import FountainKit

/// The fixture files, by name without extension.
private let fixtures = [
    "title-page", "square-bracket-cues", "notes", "lyrics",
    "notes-over-lines", "dialogue-continuity", "scene-numbers", "action-indentation",
    "boneyard",
    "sections", "page-break", "forced-elements", "full-scene",
]

private func fixture(_ name: String) throws -> String {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "fountain",
                                             subdirectory: "Fixtures"),
                           "missing fixture \(name).fountain")
    return try String(contentsOf: url, encoding: .utf8)
}

/// An element's kind and text, for comparing. Ranges change with the
/// layout, and notes follow from the text.
private struct KindAndText: Equatable, CustomStringConvertible {
    let kind: FountainElement
    let text: String
    var description: String { "\(kind): \(text.debugDescription)" }
}

private func kindsAndTexts(_ elements: [ParsedElement]) -> [KindAndText] {
    elements.map { KindAndText(kind: $0.kind, text: $0.text) }
}

/// Each speech as its speaker and the visible text of its lines, for comparing.
private func speechContents(_ text: String) -> [[String]] {
    FountainParser.speeches(from: text).map { speech in
        [speech.speaker] + speech.lines.map {
            String(FountainParser.visibleText(of: $0, in: text).trimmed)
        }
    }
}

struct FountainWriterRoundTripTests {

    @Test("Parse, write, parse keeps every element's kind and text", arguments: fixtures)
    func roundTrip(name: String) throws {
        let original = FountainParser.elements(from: try fixture(name))
        let written = FountainWriter.write(original)
        let reparsed = FountainParser.elements(from: written)
        #expect(kindsAndTexts(reparsed) == kindsAndTexts(original))
        #expect(reparsed.map(\.isInDialogue) == original.map(\.isInDialogue))
        #expect(reparsed.map { $0.notes.map(\.text) } == original.map { $0.notes.map(\.text) })
        #expect(reparsed.map(\.sceneNumber) == original.map(\.sceneNumber))
        #expect(reparsed.map(\.isDualDialogue) == original.map(\.isDualDialogue))
        #expect(speechContents(written) == speechContents(try fixture(name)),
                "every line stays in the speech it was in")
    }

    @Test("Writing is stable: written text writes back unchanged", arguments: fixtures)
    func writingIsStable(name: String) throws {
        let once = FountainWriter.write(FountainParser.elements(from: try fixture(name)))
        let twice = FountainWriter.write(FountainParser.elements(from: once))
        #expect(twice == once)
    }

    @Test("Each fixture contains the elements it is named for")
    func fixturesCoverTheirElements() throws {
        func kinds(_ name: String) throws -> [FountainElement] {
            FountainParser.elements(from: try fixture(name)).map(\.kind)
        }
        #expect(try kinds("title-page").contains(.titlePage))
        #expect(try kinds("square-bracket-cues").contains(.cue))
        #expect(try kinds("square-bracket-cues").contains(.parenthetical))
        #expect(try kinds("notes").contains(.note))
        #expect(try kinds("lyrics").contains(.lyric))
        #expect(try kinds("sections").contains(.section(level: 3)))
        #expect(try kinds("sections").contains(.synopsis))
        #expect(try kinds("page-break").contains(.pageBreak))
        #expect(try kinds("page-break").contains(.centered))
        #expect(try kinds("forced-elements").contains(.transition))
        #expect(FountainParser.elements(from: try fixture("forced-elements"))
                    .contains(where: \.isDualDialogue))
        let boneyard = FountainParser.parse(try fixture("boneyard")).map(\.element)
        #expect(boneyard.contains(.boneyard))
        #expect(!FountainWriter.write(FountainParser.elements(from: try fixture("boneyard")))
                    .contains("cut"), "hidden text is not written")
        #expect(FountainParser.elements(from: try fixture("action-indentation"))
                    .contains { $0.kind == .action && $0.text.contains("\n    two") })
        #expect(FountainParser.elements(from: try fixture("scene-numbers"))
                    .compactMap(\.sceneNumber) == ["1", "1A", "I-1-A"])

        let notes = FountainParser.elements(from: try fixture("notes-over-lines"))
        #expect(notes.contains { $0.kind == .note && $0.text.contains("\n\n") },
                "a note with a kept blank line")
        #expect(notes.contains { $0.kind == .action && $0.text.hasSuffix("[[is this") },
                "a note opening partway through action")
        #expect(notes.contains { $0.kind == .dialogue && $0.text.hasSuffix("[[check") },
                "a note opening partway through dialogue")

        let continuity = FountainParser.elements(from: try fixture("dialogue-continuity"))
        #expect(continuity.contains { $0.kind == .dialogue && $0.text.isEmpty },
                "a kept blank line in dialogue")
        #expect(continuity.contains { $0.kind == .dialogue && $0.text == "Or none for anyone." },
                "dialogue after a lyric")
    }
}

struct ParsedElementTests {

    private func elements(_ text: String) -> [KindAndText] {
        kindsAndTexts(FountainParser.elements(from: text))
    }

    @Test func kindMarkersAreRemoved() {
        let text = """
        .THE STUDY

        @McAvoy
        Hello.

        !SHOUTING
        more

        > Burn to white.

        ~La la la

        ## Scene One

        = A synopsis.

        > THE END <
        """
        #expect(elements(text) == [
            KindAndText(kind: .sceneHeading, text: "THE STUDY"),
            KindAndText(kind: .character, text: "McAvoy"),
            KindAndText(kind: .dialogue, text: "Hello."),
            KindAndText(kind: .action, text: "SHOUTING\nmore"),
            KindAndText(kind: .transition, text: "Burn to white."),
            KindAndText(kind: .lyric, text: "La la la"),
            KindAndText(kind: .section(level: 2), text: "Scene One"),
            KindAndText(kind: .synopsis, text: "A synopsis."),
            KindAndText(kind: .centered, text: "THE END"),
        ])
    }

    @Test func everythingElseIsKeptAsWritten() {
        let text = """
        BOB (V.O.) ^
        (quietly)
        It's *very* late. [[caption: break]]
        [[a note]]
        """
        #expect(elements(text).map(\.text) == [
            "BOB (V.O.)", "(quietly)", "It's *very* late. [[caption: break]]", "[[a note]]",
        ])
    }

    @Test func actionLinesWithoutABlankAreOneParagraph() {
        let text = "A kettle boils.\nSteam fills the room.\n\nThe window fogs.\n"
        let parsed = FountainParser.elements(from: text)
        #expect(kindsAndTexts(parsed) == [
            KindAndText(kind: .action, text: "A kettle boils.\nSteam fills the room."),
            KindAndText(kind: .action, text: "The window fogs."),
        ])
        #expect(text[utf16: parsed[0].range] == "A kettle boils.\nSteam fills the room.\n",
                "the range spans every line of the paragraph")
    }

    @Test func notesCarryThrough() {
        let parsed = FountainParser.elements(from: "She pours. [[louder]]\nThen sits. [[slower]]")
        #expect(parsed.count == 1)
        #expect(parsed[0].notes.map(\.text) == ["louder", "slower"])
    }

    @Test func isInDialogueMatchesTheSpeeches() {
        let text = """
        HEDDA
        ~I shall burn it
        [[caption: break]]

        ~Burn it all

        [[a note after the speech]]
        """
        #expect(FountainParser.elements(from: text).map(\.isInDialogue)
                == [false, true, true, false, false])
    }

    @Test func aNoteOverSeveralLinesIsOneElement() {
        let text = "[[A note\n  \nthat continues]]\n\nAction."
        #expect(elements(text) == [
            KindAndText(kind: .note, text: "[[A note\n\nthat continues]]"),
            KindAndText(kind: .action, text: "Action."),
        ])
        #expect(FountainParser.elements(from: text)[0].notes.map(\.text)
                == ["A note\n\nthat continues"])
    }

    @Test func aKeptBlankLineIsDialogueWithNoText() {
        let text = "HEDDA\nIs there tea?\n  \nThere is never any tea."
        let parsed = FountainParser.elements(from: text)
        #expect(kindsAndTexts(parsed) == [
            KindAndText(kind: .character, text: "HEDDA"),
            KindAndText(kind: .dialogue, text: "Is there tea?"),
            KindAndText(kind: .dialogue, text: ""),
            KindAndText(kind: .dialogue, text: "There is never any tea."),
        ])
        #expect(parsed.map(\.isInDialogue) == [false, true, true, true])
    }

    @Test func sceneNumberIsTakenOffTheHeadingText() {
        let parsed = FountainParser.elements(from: "INT. HOUSE - DAY #1A#\n\nAction.")
        #expect(parsed[0].text == "INT. HOUSE - DAY")
        #expect(parsed[0].sceneNumber == "1A")
        #expect(parsed[1].sceneNumber == nil)
    }

    @Test func dualDialogueCaretIsTakenOffTheCueText() {
        let text = "BRACK\nMe too.\n\n@mr brack (V.O.) ^\nAnd me.\n"
        let cues = FountainParser.elements(from: text).filter { $0.kind == .character }
        #expect(cues.map(\.text) == ["BRACK", "mr brack (V.O.)"])
        #expect(cues.map(\.isDualDialogue) == [false, true])
    }

    @Test func onlyACueIsDualDialogue() {
        // A caret ending another kind of line is just text.
        let parsed = FountainParser.elements(from: "She shrugs ^\n\nHEDDA\nWhy ^")
        #expect(parsed.map(\.text) == ["She shrugs ^", "HEDDA", "Why ^"])
        #expect(parsed.allSatisfy { !$0.isDualDialogue })
    }

    @Test func actionKeepsItsIndentationWithTabsAsFourSpaces() {
        let text = "The list\n  one\n\ttwo\n\t three   \n"
        #expect(elements(text) == [
            KindAndText(kind: .action, text: "The list\n  one\n    two\n     three"),
        ])
    }

    @Test func forcedActionKeepsItsIndentation() {
        #expect(elements("  !BURN IT") == [KindAndText(kind: .action, text: "  BURN IT")])
    }

    @Test func onlyActionKeepsIndentation() {
        let text = "  INT. HOUSE - DAY\n\n  HEDDA\n  Is there tea?\n"
        #expect(elements(text).map(\.text) == ["INT. HOUSE - DAY", "HEDDA", "Is there tea?"])
    }

    @Test func hiddenTextIsLeftOutOfElements() {
        let text = """
        Hedda waits. /* She paces. */ The clock ticks.
        /*

        INT. GARDEN - NIGHT

        */
        She sits.

        HEDDA /* was LOVBORG */
        Is there tea?
        /*
        BRACK
        */
        There is never any tea.
        """
        #expect(elements(text) == [
            KindAndText(kind: .action, text: "Hedda waits.  The clock ticks.\nShe sits."),
            KindAndText(kind: .character, text: "HEDDA"),
            KindAndText(kind: .dialogue, text: "Is there tea?"),
            KindAndText(kind: .dialogue, text: "There is never any tea."),
        ])
        #expect(FountainParser.outline(from: text).isEmpty, "a hidden heading is not in the outline")
    }

    @Test func pageBreakHasNoText() {
        #expect(elements("===") == [KindAndText(kind: .pageBreak, text: "")])
    }
}

struct FountainWriterTests {

    @Test func dialogueBlocksAreOnConsecutiveLinesAndElementsAreSpaced() {
        let elements = [
            ParsedElement(kind: .sceneHeading, text: "INT. KITCHEN - DAY"),
            ParsedElement(kind: .action, text: "A kettle boils."),
            ParsedElement(kind: .character, text: "MARY"),
            ParsedElement(kind: .parenthetical, text: "(whispering)"),
            ParsedElement(kind: .dialogue, text: "Are you there?"),
            ParsedElement(kind: .note, text: "[[caption: break]]"),
            ParsedElement(kind: .dialogue, text: "Hello?"),
            ParsedElement(kind: .transition, text: "CUT TO:"),
        ]
        #expect(FountainWriter.write(elements) == """
        INT. KITCHEN - DAY

        A kettle boils.

        MARY
        (whispering)
        Are you there?
        [[caption: break]]
        Hello?

        CUT TO:

        """)
    }

    @Test func markersAreAddedOnlyWhereNeeded() {
        let elements = [
            ParsedElement(kind: .sceneHeading, text: "THE STUDY"),        // needs `.`
            ParsedElement(kind: .sceneHeading, text: "INT. HALL - DAY"),  // doesn't
            ParsedElement(kind: .character, text: "McAvoy"),              // needs `@`
            ParsedElement(kind: .dialogue, text: "Hello."),
            ParsedElement(kind: .character, text: "HEDDA"),               // doesn't
            ParsedElement(kind: .dialogue, text: "Hello."),
            ParsedElement(kind: .action, text: "THE PORTRAIT\nwatches."), // needs `!`
            ParsedElement(kind: .action, text: "Rain."),                  // doesn't
            ParsedElement(kind: .transition, text: "Burn to white."),     // needs `>`
            ParsedElement(kind: .transition, text: "CUT TO:"),            // doesn't
        ]
        #expect(FountainWriter.write(elements) == """
        .THE STUDY

        INT. HALL - DAY

        @McAvoy
        Hello.

        HEDDA
        Hello.

        !THE PORTRAIT
        !watches.

        Rain.

        > Burn to white.

        CUT TO:

        """)
    }

    @Test func aCueWithNothingUnderItIsForced() {
        // A plain uppercase line followed by a blank line is action, so a cue
        // with no dialogue yet needs its `@` to stay a cue.
        let written = FountainWriter.write([ParsedElement(kind: .character, text: "HEDDA")])
        #expect(written == "@HEDDA\n")
        #expect(FountainParser.elements(from: written).map(\.kind) == [.character])
    }

    @Test func titlePageAndLyricsStayOnConsecutiveLines() {
        let elements = [
            ParsedElement(kind: .titlePage, text: "Title: Hedda Gabler"),
            ParsedElement(kind: .titlePage, text: "Author: Henrik Ibsen"),
            ParsedElement(kind: .lyric, text: "Burn it"),
            ParsedElement(kind: .lyric, text: "Burn it all"),
        ]
        #expect(FountainWriter.write(elements) == """
        Title: Hedda Gabler
        Author: Henrik Ibsen

        ~Burn it
        ~Burn it all

        """)
    }

    @Test("A lyric or note outside a speech stays outside it")
    func lyricsAndNotesOutsideASpeech() {
        let elements = [
            ParsedElement(kind: .character, text: "HEDDA"),
            ParsedElement(kind: .lyric, text: "I shall burn it", isInDialogue: true),
            ParsedElement(kind: .lyric, text: "Burn it all", isInDialogue: false),
            ParsedElement(kind: .note, text: "[[after the song]]", isInDialogue: false),
        ]
        let written = FountainWriter.write(elements)
        #expect(written == "HEDDA\n~I shall burn it\n\n~Burn it all\n\n[[after the song]]\n")
        #expect(FountainParser.speeches(from: written).map(\.lines.count) == [1])
    }

    @Test func withoutTheFlagAnElementAfterASpeechJoinsIt() {
        let elements = [
            ParsedElement(kind: .character, text: "HEDDA"),
            ParsedElement(kind: .dialogue, text: "Is there tea?"),
            ParsedElement(kind: .note, text: "[[caption: break]]"),
        ]
        #expect(FountainWriter.write(elements) == "HEDDA\nIs there tea?\n[[caption: break]]\n")
    }

    @Test func keptBlankLinesAreWrittenAsTwoSpaces() {
        let elements = [
            ParsedElement(kind: .character, text: "HEDDA"),
            ParsedElement(kind: .dialogue, text: "Is there tea?"),
            ParsedElement(kind: .dialogue, text: ""),
            ParsedElement(kind: .dialogue, text: "There is never any tea."),
            ParsedElement(kind: .note, text: "[[A note\n\nthat continues]]"),
        ]
        #expect(FountainWriter.write(elements) == """
        HEDDA
        Is there tea?
        \u{20}\u{20}
        There is never any tea.
        [[A note
        \u{20}\u{20}
        that continues]]

        """)
    }

    @Test func elementsANoteSpansAreOnConsecutiveLines() {
        // Built by hand, with no ranges: the writer pairs `[[` with `]]`.
        let elements = [
            ParsedElement(kind: .action, text: "She pours. [[is this"),
            ParsedElement(kind: .note, text: ""),
            ParsedElement(kind: .action, text: "too slow?]] She sits."),
            ParsedElement(kind: .action, text: "The kettle boils."),
        ]
        let written = FountainWriter.write(elements)
        #expect(written == "She pours. [[is this\n  \ntoo slow?]] She sits.\n\nThe kettle boils.\n")
        #expect(kindsAndTexts(FountainParser.elements(from: written)) == kindsAndTexts(elements))
    }

    @Test func anUnclosedNoteDoesNotJoinElementsBuiltByHand() {
        let elements = [
            ParsedElement(kind: .action, text: "A kettle [[boils"),
            ParsedElement(kind: .action, text: "More."),
            ParsedElement(kind: .action, text: "Still more."),
        ]
        #expect(FountainWriter.write(elements) == "A kettle [[boils\n\nMore.\n\nStill more.\n")
    }

    @Test func anUnclosedNoteDoesNotJoinParsedElements() {
        // The parser read `[[` as text, because a blank line came before
        // `]]`. The writer must keep that blank line.
        let text = "She pours. [[is this\n\nToo slow?]] She sits.\n"
        let parsed = FountainParser.elements(from: text)
        #expect(parsed.allSatisfy { $0.notes.isEmpty })
        #expect(FountainWriter.write(parsed) == text)
    }

    @Test func aHeadingIsFollowedByABlankLine() {
        let elements = [
            ParsedElement(kind: .sceneHeading, text: "INT. HOUSE - DAY"),
            ParsedElement(kind: .action, text: "Mary enters."),
        ]
        let written = FountainWriter.write(elements)
        #expect(written == "INT. HOUSE - DAY\n\nMary enters.\n")
        #expect(kindsAndTexts(FountainParser.elements(from: written)) == kindsAndTexts(elements))
    }

    @Test func sceneNumbersAreWrittenBack() {
        let elements = [
            ParsedElement(kind: .sceneHeading, text: "INT. HOUSE - DAY", sceneNumber: "1A"),
            ParsedElement(kind: .sceneHeading, text: "THE SHED", sceneNumber: "2"),
        ]
        #expect(FountainWriter.write(elements) == "INT. HOUSE - DAY #1A#\n\n.THE SHED #2#\n")
    }

    @Test func dualDialogueIsWrittenBack() {
        let elements = [
            ParsedElement(kind: .character, text: "BRACK"),
            ParsedElement(kind: .dialogue, text: "Me too."),
            ParsedElement(kind: .character, text: "mr brack", isDualDialogue: true),
            ParsedElement(kind: .dialogue, text: "And me."),
        ]
        let written = FountainWriter.write(elements)
        #expect(written == "BRACK\nMe too.\n\n@mr brack ^\nAnd me.\n")
        #expect(FountainParser.elements(from: written).map(\.isDualDialogue)
                == [false, false, true, false])
    }

    @Test func indentedActionIsWrittenWithItsSpaces() {
        let elements = [
            ParsedElement(kind: .action, text: "The list\n    one"),
            ParsedElement(kind: .action, text: "    BURN IT\nNow."),
        ]
        let written = FountainWriter.write(elements)
        // The second starts with a line in capitals with text below it, so it
        // would read as a cue and dialogue without `!`, which goes after the
        // indentation.
        #expect(written == "The list\n    one\n\n    !BURN IT\n!Now.\n")
        #expect(kindsAndTexts(FountainParser.elements(from: written)) == kindsAndTexts(elements))
    }

    @Test func nothingWritesNothing() {
        #expect(FountainWriter.write([]) == "")
        #expect(FountainWriter.write([ParsedElement(kind: .empty, text: "")]) == "")
    }

    @Test func dialogueThatCannotBeForcedIsWrittenAsGiven() {
        // Fountain has no way to force dialogue, so a line that would read as
        // something else is written as it is rather than changed.
        let elements = [
            ParsedElement(kind: .character, text: "HEDDA"),
            ParsedElement(kind: .dialogue, text: "!Never."),
        ]
        #expect(FountainWriter.write(elements) == "HEDDA\n!Never.\n")
    }
}
