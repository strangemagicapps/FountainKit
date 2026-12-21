//
//  MarginMarkOverlayView.swift
//  FountainUI
//
//  Draws the host's margin marks over the left text-container inset of the
//  editor, beside their paragraphs. Like the element-type gutter overlay, it
//  shares the text view's flipped coordinate space, so a mark scrolls with
//  its paragraph. Unlike that overlay, it takes clicks, but only on a mark:
//  everywhere else it is transparent, so the text view keeps its editing
//  behaviour. Pointing at a mark shows a tooltip; clicking it shows a
//  popover; VoiceOver sees each mark as a button.
//

import AppKit
import SwiftUI

final class MarginMarkOverlayView: NSView {

    /// One drawn mark: the combined marks of one paragraph.
    struct Placement: Equatable {
        let severity: MarginMark.Severity
        let message: String
        /// The vertical centre of the paragraph's first line, in
        /// text-container coordinates.
        let midY: CGFloat
    }

    /// Width of the margin column that holds the marks.
    static let columnWidth: CGFloat = 22

    /// Point size of a mark's symbol.
    private static let symbolPointSize: CGFloat = 11

    var placements: [Placement] = [] {
        didSet {
            guard placements != oldValue else { return }
            // A popover is a snapshot of its message. Close it when its mark
            // is gone, so that it never shows a finding that the host removed.
            if let shownPlacement, !placements.contains(shownPlacement) {
                closePopover()
            }
            needsDisplay = true
            rebuildToolTips()
            window?.invalidateCursorRects(for: self)
            accessibilityElements = placements.indices.map { MarkElement(overlay: self, index: $0) }
            // The window's accessibility hit test goes down the views, and
            // the overlay is the view on top of a mark. With the buttons as
            // its children, AppKit finds the button under the point. Without
            // them, it answers with the text view.
            setAccessibilityChildren(accessibilityElements)
        }
    }

    /// Supplies the live `textContainerOrigin`, which offsets container-space
    /// Ys into this view's coordinate space.
    var originProvider: () -> NSPoint = { .zero }

    /// The accessibility elements of the marks, one per placement.
    private(set) var accessibilityElements: [MarkElement] = []

    /// The open popover, or `nil`.
    private(set) var popover: NSPopover?

    /// The placement that the open popover shows, or `nil`.
    private var shownPlacement: Placement?

    override var isFlipped: Bool { true }

    /// The rectangle of the mark at `index`, in this view's coordinates.
    func rect(at index: Int) -> NSRect {
        let size = Self.symbolPointSize + 4
        let midY = originProvider().y + placements[index].midY
        return NSRect(x: (Self.columnWidth - size) / 2 + 2, y: midY - size / 2, width: size, height: size)
    }

    /// The mark at `point`, in this view's coordinates. The hit targets of
    /// marks on adjacent lines can overlap, so take the mark whose centre is
    /// nearest to the point.
    func index(at point: NSPoint) -> Int? {
        placements.indices
            .filter { rect(at: $0).insetBy(dx: -2, dy: -2).contains(point) }
            .min { abs(rect(at: $0).midY - point.y) < abs(rect(at: $1).midY - point.y) }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        for index in placements.indices {
            let rect = rect(at: index)
            guard rect.intersects(dirtyRect), let image = Self.image(for: placements[index].severity) else { continue }
            let imageRect = NSRect(
                x: rect.midX - image.size.width / 2, y: rect.midY - image.size.height / 2,
                width: image.size.width, height: image.size.height)
            image.draw(in: imageRect, from: .zero, operation: .sourceOver,
                       fraction: 1, respectFlipped: true, hints: nil)
        }
    }

    private static func image(for severity: MarginMark.Severity) -> NSImage? {
        let color: NSColor = switch severity {
        case .note: .secondaryLabelColor
        case .warning: .systemYellow
        case .error: .systemRed
        }
        let configuration = NSImage.SymbolConfiguration(pointSize: symbolPointSize, weight: .regular)
            .applying(.init(paletteColors: [color]))
        return NSImage(systemSymbolName: severity.symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
    }

    // MARK: Clicks, tooltips and the cursor

    /// Take a click only on a mark. Everywhere else the text view gets it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let superview else { return nil }
        let local = convert(point, from: superview)
        return index(at: local) == nil ? nil : self
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let index = index(at: point) {
            showPopover(at: index)
        }
    }

    override func resetCursorRects() {
        for index in placements.indices {
            addCursorRect(rect(at: index), cursor: .arrow)
        }
    }

    private func rebuildToolTips() {
        removeAllToolTips()
        for index in placements.indices {
            addToolTip(rect(at: index), owner: self, userData: nil)
        }
    }

    /// Shows the message of the mark at `index` in a popover beside it.
    func showPopover(at index: Int) {
        guard placements.indices.contains(index) else { return }
        closePopover()
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView:
            Text(placements[index].message)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 320, alignment: .leading)
                .padding(12)
        )
        popover.show(relativeTo: rect(at: index), of: self, preferredEdge: .maxX)
        self.popover = popover
        shownPlacement = placements[index]
    }

    /// Shows the popover of a placement, if the overlay still has it.
    ///
    /// - Returns: `false` if the overlay no longer has the placement.
    @discardableResult
    func showPopover(for placement: Placement) -> Bool {
        guard let index = placements.firstIndex(of: placement) else { return false }
        showPopover(at: index)
        return true
    }

    private func closePopover() {
        popover?.close()
        popover = nil
        shownPlacement = nil
    }

    // MARK: Accessibility

    /// One mark, as a button that VoiceOver and UI tests can find.
    ///
    /// The overlay makes new elements each time the marks change. VoiceOver
    /// can keep an old element, so the element finds its mark by its
    /// placement, not by its index. If the mark is gone, a press does
    /// nothing and the frame is empty.
    ///
    /// The frame is calculated from the overlay each time AppKit asks for
    /// it, so it follows scrolling. Do not use a frame in parent space here:
    /// AppKit reads it as unflipped, and the text view is flipped, so the
    /// button was upside down from its mark.
    final class MarkElement: NSAccessibilityElement {
        private let press: @MainActor @Sendable () -> Bool
        private let frame: @MainActor @Sendable () -> NSRect

        @MainActor
        init(overlay: MarginMarkOverlayView, index: Int) {
            let placement = overlay.placements[index]
            press = { [weak overlay] in overlay?.showPopover(for: placement) ?? false }
            frame = { [weak overlay] in
                guard let overlay, let index = overlay.placements.firstIndex(of: placement) else { return .zero }
                return NSAccessibility.screenRect(fromView: overlay, rect: overlay.rect(at: index))
            }
            super.init()
            setAccessibilityRole(.button)
            setAccessibilityIdentifier("fountainEditor.marginMark")
            setAccessibilityLabel(placement.message)
            setAccessibilityParent(overlay.superview)
        }

        /// AppKit asks for accessibility on the main thread.
        override func accessibilityFrame() -> NSRect {
            let frame = frame
            return MainActor.assumeIsolated { frame() }
        }

        /// AppKit asks for accessibility on the main thread.
        override func accessibilityPerformPress() -> Bool {
            let press = press
            return MainActor.assumeIsolated { press() }
        }
    }
}

extension MarginMarkOverlayView: NSViewToolTipOwner {
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag,
              point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        index(at: point).map { placements[$0].message } ?? ""
    }
}
