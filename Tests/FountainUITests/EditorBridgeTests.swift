//
//  EditorBridgeTests.swift
//  FountainUITests
//
//  The bridge forwards requests from SwiftUI to the editor's text view.
//

import AppKit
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

    @Test func performFindActionCallsTheTextViewHandler() {
        let bridge = EditorBridge()
        var actions: [NSTextFinder.Action] = []
        bridge.findHandler = { actions.append($0) }

        bridge.performFindAction(.showFindInterface)
        bridge.performFindAction(.nextMatch)

        #expect(actions == [.showFindInterface, .nextMatch])
    }

    @Test func performFindActionDoesNothingBeforeTheEditorAppears() {
        EditorBridge().performFindAction(.showFindInterface)
    }
}
