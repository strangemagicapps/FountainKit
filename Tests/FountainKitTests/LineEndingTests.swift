//
//  LineEndingTests.swift
//  FountainKitTests
//
//  Which characters end a line, and what each line's range covers. Written
//  against the NSString line splitting the parser used before, so the
//  standard-library version is held to the same behaviour.
//

import Testing
@testable import FountainKit

struct LineEndingTests {

    /// Each line's range, in UTF-16 offsets.
    private func ranges(_ text: String) -> [Range<Int>] {
        FountainParser.parse(text).map(\.range)
    }

    @Test("Each terminator ends a line, and the range includes it",
          arguments: [
            ("\n", 1), ("\r\n", 2), ("\r", 1),
            ("\u{2028}", 1), ("\u{2029}", 1), ("\u{85}", 1),
          ])
    func terminatorsEndALine(terminator: String, length: Int) {
        #expect(ranges("a" + terminator + "b") == [0..<(1 + length), (1 + length)..<(2 + length)])
    }

    @Test("A CRLF pair is one terminator, even between blank lines")
    func crlfIsOneTerminator() {
        let text = "a\r\n\r\nb"
        #expect(ranges(text) == [0..<3, 3..<5, 5..<6])
        #expect(FountainParser.parse(text).map(\.element) == [.action, .empty, .action])
    }

    @Test("Vertical tab and form feed do not end a line", arguments: ["\u{0B}", "\u{0C}"])
    func otherControlsDoNotEndALine(control: String) {
        #expect(ranges("a" + control + "b") == [0..<3])
    }

    @Test func aLineOfOnlyAFormFeedIsBlank() {
        // Swift counts a form feed as whitespace, so a line holding only one
        // is blank. The NSString version read it as action.
        #expect(FountainParser.parse("a\n\u{0C}\nb").map(\.element) == [.action, .empty, .action])
    }

    @Test func aTrailingTerminatorAddsNoEmptyLine() {
        #expect(ranges("a\n") == [0..<2])
        #expect(ranges("a\r\n") == [0..<3])
    }

    @Test func emptyTextHasNoLines() {
        #expect(ranges("").isEmpty)
    }

    @Test func rangesCountUTF16AcrossLines() {
        // The teapot is two UTF-16 units, so the second line starts at 4.
        #expect(ranges("🫖a\nb") == [0..<4, 4..<5])
    }

    @Test("Dialogue works the same with CRLF line endings")
    func crlfScript() {
        let text = "INT. KITCHEN - DAY\r\n\r\nHEDDA\r\nIs there tea?\r\n"
        #expect(FountainParser.parse(text).map(\.element)
                == [.sceneHeading, .empty, .character, .dialogue])
        #expect(FountainParser.speeches(from: text).map(\.speaker) == ["HEDDA"])
    }
}
