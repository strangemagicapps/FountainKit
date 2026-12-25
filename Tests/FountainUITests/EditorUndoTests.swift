//
//  EditorUndoTests.swift
//  FountainUITests
//
//  Undo and redo change the text view directly, and the host's text follows.
//

import AppKit
import Testing
@testable import FountainUI

@MainActor
struct EditorUndoTests {

    private let script = "FIRST WITCH\nWhen shall we three meet again?\n"

    @Test func undoAndRedoOfTypingUpdateTheHostText() throws {
        let editor = try EditorHarness(text: script)
        editor.type("INT. HEATH\n\n", at: 0)
        #expect(editor.host.text == "INT. HEATH\n\n" + script)

        editor.undoManager.undo()
        #expect(editor.textView.string == script)
        #expect(editor.host.text == script)

        editor.undoManager.redo()
        #expect(editor.textView.string == "INT. HEATH\n\n" + script)
        #expect(editor.host.text == "INT. HEATH\n\n" + script)
    }

    @Test func undoUpdatesTheParsedLines() throws {
        let editor = try EditorHarness(text: script)
        let textView = try #require(editor.textView as? GutterTextView)
        let lineCount = textView.parsedLines.count
        editor.type("INT. HEATH\n\n", at: 0)
        #expect(textView.parsedLines.count == lineCount + 2)

        editor.undoManager.undo()

        #expect(textView.parsedLines.count == lineCount)
    }

    /// The text view hasn't seen the host's change yet, so its own text is old
    /// and must not replace the host's.
    @Test func undoOfAHostChangeKeepsTheHostText() throws {
        let editor = try EditorHarness(text: script)
        let host = editor.host
        editor.undoManager.beginUndoGrouping()
        editor.undoManager.registerUndo(withTarget: host) { host in
            MainActor.assumeIsolated { host.text = "ACT TWO\n" }
        }
        editor.undoManager.endUndoGrouping()

        editor.undoManager.undo()

        #expect(host.text == "ACT TWO\n")
    }
}
