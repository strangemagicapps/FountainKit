//
//  EditorBridgeTests.swift
//  FountainUITests
//
//  The bridge forwards requests from SwiftUI to the editor's text view.
//

import Testing
@testable import FountainUI

@MainActor
struct EditorBridgeTests {

    @Test func breakUndoCoalescingCallsTheTextViewHandler() {
        let bridge = EditorBridge()
        var calls = 0
        bridge.undoCoalescingHandler = { calls += 1 }

        bridge.breakUndoCoalescing()

        #expect(calls == 1)
    }

    @Test func breakUndoCoalescingDoesNothingBeforeTheEditorAppears() {
        EditorBridge().breakUndoCoalescing()
    }
}
