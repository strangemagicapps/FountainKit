//
//  MarginMarkTests.swift
//  FountainUITests
//
//  The editor draws each host mark beside the paragraph that contains its
//  location, combines the marks of one paragraph, and shows them to
//  accessibility as buttons.
//

import AppKit
import SwiftUI
import Testing
@testable import FountainUI

@MainActor
struct MarginMarkTests {

    private func mark(_ id: String, at location: Int, severity: MarginMark.Severity = .warning) -> MarginMark {
        MarginMark(id: id, location: location, message: "Message \(id)", severity: severity)
    }

    @Test func marksInARangeIncludeTheStartAndExcludeTheEnd() {
        let marks = [mark("a", at: 0), mark("b", at: 5), mark("c", at: 9), mark("d", at: 10)]

        #expect(MarginMark.marks(marks, in: 5..<10).map(\.id) == ["b", "c"])
        #expect(MarginMark.marks(marks, in: 1..<5).isEmpty)
        #expect(MarginMark.marks(marks, in: 0..<100).count == 4)
    }

    @Test func combinedMarksTakeTheMostSevereAndEveryMessage() throws {
        let combined = try #require(MarginMark.combined([
            mark("a", at: 0, severity: .note),
            mark("b", at: 1, severity: .error),
            mark("c", at: 2, severity: .warning),
        ]))

        #expect(combined.severity == .error)
        #expect(combined.message == "Message a\nMessage b\nMessage c")
        #expect(MarginMark.combined([MarginMark]()) == nil)
    }

    /// An editor in a window, laid out, and its text view.
    private func editor(text: String, marks: [MarginMark]?) throws -> (NSWindow, GutterTextView) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView:
            FountainEditor(text: .constant(text), bridge: EditorBridge(), marginMarks: marks))
        window.layoutIfNeeded()
        let textView = try #require(Self.textView(in: window.contentView))
        textView.textLayoutManager?.textViewportLayoutController.layoutViewport()
        return (window, textView)
    }

    private static func textView(in view: NSView?) -> GutterTextView? {
        guard let view else { return nil }
        if let textView = view as? GutterTextView { return textView }
        return view.subviews.lazy.compactMap { textView(in: $0) }.first
    }

    private func markLabels(of textView: GutterTextView) -> [String] {
        (textView.accessibilityChildren() ?? [])
            .compactMap { $0 as? MarginMarkOverlayView.MarkElement }
            .compactMap { $0.accessibilityLabel() }
    }

    @Test func eachParagraphWithMarksHasOneButtonWithAllItsMessages() throws {
        let text = "FIRST WITCH\nWhen shall we three meet again?\n\nSECOND WITCH\nWhen the hurlyburly's done.\n"
        let secondSpeech = (text as NSString).range(of: "When the").location
        let (window, textView) = try editor(text: text, marks: [
            mark("1", at: 13),
            mark("2", at: secondSpeech, severity: .error),
            mark("3", at: secondSpeech + 5),
        ])
        defer { window.close() }

        #expect(markLabels(of: textView) == ["Message 1", "Message 2\nMessage 3"])
    }

    @Test func marksAddAColumnToTheLeftMargin() throws {
        let (plainWindow, plain) = try editor(text: "Hello\n", marks: nil)
        defer { plainWindow.close() }
        let (markedWindow, marked) = try editor(text: "Hello\n", marks: [])
        defer { markedWindow.close() }

        #expect(marked.textContainerInset.width == plain.textContainerInset.width + MarginMarkOverlayView.columnWidth)
        #expect(markLabels(of: marked).isEmpty)
    }

    @Test func aClickOnlyHitsTheOverlayOnAMark() throws {
        let (window, textView) = try editor(text: "FIRST WITCH\nWhen?\n", marks: [mark("1", at: 13)])
        defer { window.close() }
        let overlay = try #require(textView.subviews.compactMap { $0 as? MarginMarkOverlayView }.first)
        let markRect = overlay.rect(at: 0)

        let onMark = overlay.convert(NSPoint(x: markRect.midX, y: markRect.midY), to: textView)
        let inText = overlay.convert(NSPoint(x: 200, y: markRect.midY), to: textView)

        #expect(overlay.hitTest(onMark) === overlay)
        #expect(overlay.hitTest(inText) == nil)
    }

    // MARK: - The overlay alone

    private func placement(_ message: String, midY: CGFloat) -> MarginMarkOverlayView.Placement {
        .init(severity: .warning, message: message, midY: midY)
    }

    /// An overlay in a window, so that it can show popovers.
    private func overlay(_ placements: [MarginMarkOverlayView.Placement]) -> (NSWindow, MarginMarkOverlayView) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let overlay = MarginMarkOverlayView(frame: NSRect(x: 0, y: 0, width: 300, height: 300))
        window.contentView = overlay
        overlay.placements = placements
        return (window, overlay)
    }

    @Test func overlappingHitTargetsChooseTheNearestMark() {
        // The marks are 14 points apart, so their hit targets overlap.
        let (window, overlay) = overlay([placement("Upper", midY: 10), placement("Lower", midY: 24)])
        defer { window.close() }

        #expect(overlay.index(at: NSPoint(x: 11, y: 18)) == 1)
        #expect(overlay.index(at: NSPoint(x: 11, y: 16)) == 0)
    }

    @Test func aPopoverClosesWhenItsMarkIsGone() throws {
        let upper = placement("Upper", midY: 10)
        let (window, overlay) = overlay([upper, placement("Lower", midY: 40)])
        defer { window.close() }

        overlay.showPopover(at: 0)
        let popover = try #require(overlay.popover)
        overlay.placements = [upper]
        #expect(overlay.popover === popover)

        overlay.placements = [placement("Upper, changed", midY: 10)]
        #expect(overlay.popover == nil)
    }

    @Test func anOldAccessibilityButtonDoesNotOpenAnotherMark() throws {
        let (window, overlay) = overlay([placement("A", midY: 10)])
        defer { window.close() }
        let oldButton = try #require(overlay.accessibilityElements.first)

        overlay.placements = [placement("B", midY: 10)]

        #expect(oldButton.accessibilityPerformPress() == false)
        #expect(overlay.popover == nil)
        #expect(overlay.accessibilityElements.first?.accessibilityPerformPress() == true)
        #expect(overlay.popover != nil)
    }

    @Test func anAccessibilityButtonIsWhereItsMarkIsOnScreen() throws {
        // The text view is flipped. The button must still cover the mark.
        let (window, textView) = try editor(text: "FIRST WITCH\nWhen?\n\nSECOND WITCH\nSoon.\n", marks: [mark("1", at: 13)])
        defer { window.close() }
        let overlay = try #require(textView.subviews.compactMap { $0 as? MarginMarkOverlayView }.first)
        let button = try #require(overlay.accessibilityElements.first)

        let expected = NSAccessibility.screenRect(fromView: overlay, rect: overlay.rect(at: 0))

        #expect(button.accessibilityFrame() == expected)
    }

    @Test func anAccessibilityHitTestOnAMarkFindsItsButton() throws {
        let (window, textView) = try editor(text: "FIRST WITCH\nWhen?\n\nSECOND WITCH\nSoon.\n", marks: [mark("1", at: 13)])
        defer { window.close() }
        let overlay = try #require(textView.subviews.compactMap { $0 as? MarginMarkOverlayView }.first)
        let button = try #require(overlay.accessibilityElements.first)
        let frame = button.accessibilityFrame()

        // Ask the window, as VoiceOver and XCUI do. The window goes down the
        // views, and the overlay is the view on top of a mark.
        let onMark = window.accessibilityHitTest(NSPoint(x: frame.midX, y: frame.midY))
        let inText = window.accessibilityHitTest(NSPoint(x: frame.midX + 200, y: frame.midY))

        #expect((onMark as AnyObject?) === button)
        #expect(!(inText is MarginMarkOverlayView.MarkElement))
    }
}
