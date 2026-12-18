//
//  StringHelpersTests.swift
//  FountainKitTests
//

import Testing
@testable import FountainKit

struct StringHelpersTests {

    @Test func slicesByUTF16Offsets() {
        // The teapot is two UTF-16 units, so "Tea" starts at offset 3, not 2.
        let text = "🫖 Tea\nHot."
        #expect(text[utf16: 3..<6] == "Tea")
        #expect(text[utf16: 7..<11] == "Hot.")
        #expect(text[utf16: 0..<0] == "")
    }

    @Test func slicesAParsedLine() {
        let text = "🫖 Tea.\nHEDDA\n"
        let lines = FountainParser.parse(text)
        #expect(lines.map { text[utf16: $0.range] } == ["🫖 Tea.\n", "HEDDA\n"])
    }

    @Test func trimsWhitespaceAndLineBreaks() {
        #expect("  Hello.\r\n".trimmed == "Hello.")
        #expect("\t Two  words \n".trimmed == "Two  words")
        #expect("   ".trimmed == "")
        #expect("".trimmed == "")
    }

    @Test func trimsAByteOrderMark() {
        #expect("\u{FEFF}Title: Macbeth\n".trimmed == "Title: Macbeth")
        #expect("\u{FEFF}".trimmed == "")
    }
}
