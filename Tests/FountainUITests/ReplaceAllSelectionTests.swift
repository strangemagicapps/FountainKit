//
//  ReplaceAllSelectionTests.swift
//  FountainUITests
//
//  Undo and redo of a Replace All keep the user's place in the script.
//

import AppKit
import Testing
@testable import FountainUI

@MainActor
struct ReplaceAllSelectionTests {

    /// "three" at 0, 10 and 20 becomes "four": each place moves one back.
    private let replaced = ReplacedRanges([
        .init(range: NSRange(location: 0, length: 5), newLength: 4),
        .init(range: NSRange(location: 10, length: 5), newLength: 4),
        .init(range: NSRange(location: 20, length: 5), newLength: 4),
    ])

    @Test func anOffsetMovesWithTheReplacementsBeforeIt() {
        #expect(replaced.newOffset(for: 0) == 0)
        #expect(replaced.newOffset(for: 3) == 0)
        #expect(replaced.newOffset(for: 5) == 4)
        #expect(replaced.newOffset(for: 10) == 9)
        #expect(replaced.newOffset(for: 15) == 13)
        #expect(replaced.newOffset(for: 30) == 27)
    }

    @Test func theInverseGoesBackToTheSamePlace() {
        #expect(replaced.inverse.inverse == replaced)
        for offset in [0, 5, 7, 10, 15, 18, 20, 25, 30] {
            #expect(replaced.inverse.newOffset(for: replaced.newOffset(for: offset)) == offset)
        }
    }

    @Test(arguments: [false, true])
    func undoAndRedoOfReplaceAllKeepTheCaret(usesTextKit1: Bool) throws {
        let line = "When shall we three meet again?\n"
        let script = String(repeating: line, count: 20)
        let editor = try EditorHarness(text: script)
        let textView = editor.textView
        // AppKit chooses a different wrong selection in each text system.
        if usesTextKit1 { _ = textView.layoutManager }
        #expect((textView.textLayoutManager == nil) == usesTextKit1)

        let string = script as NSString
        var ranges: [NSRange] = []
        var start = 0
        while case let range = string.range(of: "three", range: NSRange(location: start, length: string.length - start)),
              range.location != NSNotFound {
            ranges.append(range)
            start = range.upperBound
        }
        // What the find bar does for Replace All.
        editor.undoManager.beginUndoGrouping()
        #expect(textView.shouldChangeText(inRanges: ranges.map { NSValue(range: $0) },
                                          replacementStrings: ranges.map { _ in "four" }))
        for range in ranges.reversed() { textView.textStorage?.replaceCharacters(in: range, with: "four") }
        textView.didChangeText()
        editor.undoManager.endUndoGrouping()
        let new = script.replacingOccurrences(of: "three", with: "four")
        #expect(editor.host.text == new)

        // The start of "meet" on the eleventh line, in each text.
        let newCaret = 10 * (line.count - 1) + 19
        let oldCaret = 10 * line.count + 20
        textView.setSelectedRange(NSRange(location: newCaret, length: 0))

        for _ in 1...2 {
            editor.undoManager.undo()
            #expect(editor.host.text == script)
            #expect(textView.selectedRange() == NSRange(location: oldCaret, length: 0))

            editor.undoManager.redo()
            #expect(editor.host.text == new)
            #expect(textView.selectedRange() == NSRange(location: newCaret, length: 0))
        }
    }
}
