//
//  EditorHarness.swift
//  FountainUITests
//
//  Puts a `FountainEditor` in a window that never shows, so tests can use its
//  real text view.
//

import AppKit
import Observation
import SwiftUI
import Testing
@testable import FountainUI

@MainActor
final class EditorHarness {

    @Observable final class Host {
        var text: String
        init(text: String) { self.text = text }
    }

    private struct HostView: View {
        @Bindable var host: Host
        let bridge: EditorBridge
        var body: some View { FountainEditor(text: $host.text, bridge: bridge) }
    }

    let host: Host
    let bridge = EditorBridge()
    let textView: NSTextView
    let undoManager: UndoManager
    private let window: NSWindow

    init(text: String) throws {
        let host = Host(text: text)
        let content = NSHostingView(rootView: HostView(host: host, bridge: bridge))
        content.frame = NSRect(x: 0, y: 0, width: 700, height: 300)
        let window = NSWindow(contentRect: content.frame, styleMask: [.titled],
                              backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = content
        content.layoutSubtreeIfNeeded()

        let textView = try #require(Self.textView(in: content))
        window.makeFirstResponder(textView)
        self.host = host
        self.window = window
        self.textView = textView
        undoManager = try #require(textView.undoManager)
        // Each undo group is explicit, so a test doesn't depend on the run loop.
        undoManager.groupsByEvent = false
    }

    /// Types `text` at `location`, as one undo step.
    func type(_ text: String, at location: Int) {
        undoManager.beginUndoGrouping()
        textView.insertText(text, replacementRange: NSRange(location: location, length: 0))
        undoManager.endUndoGrouping()
    }

    private static func textView(in view: NSView) -> NSTextView? {
        if let textView = view as? NSTextView { return textView }
        return view.subviews.lazy.compactMap { Self.textView(in: $0) }.first
    }
}
