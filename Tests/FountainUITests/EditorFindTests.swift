//
//  EditorFindTests.swift
//  FountainUITests
//
//  The bridge opens and closes the find bar of the text view, and a search
//  leaves the script as it was.
//

import AppKit
import Testing
@testable import FountainUI

@MainActor
struct EditorFindTests {

    private let script = "FIRST WITCH\nWhen shall we three meet again?\n"

    @Test func theBridgeShowsAndHidesTheFindBar() throws {
        let editor = try EditorHarness(text: script)
        let scrollView = try #require(editor.textView.enclosingScrollView)
        #expect(!scrollView.isFindBarVisible)

        editor.bridge.performFindAction(.showFindInterface)
        #expect(scrollView.isFindBarVisible)

        editor.bridge.performFindAction(.hideFindInterface)
        #expect(!scrollView.isFindBarVisible)
        #expect(editor.host.text == script)
        #expect(!editor.undoManager.canUndo)
    }
}
