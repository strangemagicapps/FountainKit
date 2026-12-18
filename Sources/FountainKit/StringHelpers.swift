//
//  StringHelpers.swift
//  FountainKit
//
//  Small standard-library helpers for slicing text by the UTF-16 offsets the
//  parser reports, and for trimming it.
//
//  Offsets are UTF-16 because the editor's text storage counts that way (see
//  ``ParsedLine``). These turn them into `String.Index` values with the
//  standard library alone, so code that reads the text works in Swift strings
//  throughout.
//

extension String {

    /// The text at UTF-16 offsets `range`.
    ///
    /// The offsets must fall on character boundaries in this string, as
    /// ``ParsedLine`` and ``Note`` ranges do.
    subscript(utf16 range: Range<Int>) -> Substring {
        let start = String.Index(utf16Offset: range.lowerBound, in: self)
        let end = String.Index(utf16Offset: range.upperBound, in: self)
        return self[start..<end]
    }
}

extension StringProtocol {

    /// This text without leading or trailing whitespace, line breaks
    /// included, or byte-order marks.
    ///
    /// A byte-order mark (U+FEFF) is not whitespace, but some editors put one
    /// at the start of a file. Trimming it here means the first line of such
    /// a file is classified as though the mark were not there, while ranges
    /// still count it, so they stay offsets into the original text.
    var trimmed: SubSequence {
        let isTrimmed: (Character) -> Bool = { $0.isWhitespace || $0 == "\u{FEFF}" }
        let start = firstIndex { !isTrimmed($0) } ?? endIndex
        let end = lastIndex { !isTrimmed($0) }.map(index(after:)) ?? start
        return self[start..<end]
    }
}
