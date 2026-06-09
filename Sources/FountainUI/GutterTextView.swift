//
//  GutterTextView.swift
//  FountainUI
//
//  An `NSTextView` subclass that draws a left-hand gutter labelling each
//  paragraph with its `FountainElement` type ("Scene", "Character",
//  "Parenthetical", …). The labels make the parser's per-line classification
//  visible while writing — both as a structural map and as a confidence check
//  when the auto-detection guesses.
//
//  The labels are sourced from the new (macOS 27) public
//  `NSTextViewportLayoutControllerDelegate` conformance on `NSTextView`: as the
//  text view lays out each visible `NSTextLayoutFragment`, we record the
//  fragment's element label and document Y, then paint them in a transparent
//  overlay pinned over the left text-container inset. Drawing happens in an
//  overlay subview (not `draw(_:)`) because a TextKit 2 text view renders its
//  glyphs into sublayers; an overlay reliably sits above them.
//

import AppKit
import FountainKit

final class GutterTextView: NSTextView {

    /// Width of the left text-container inset reserved for the gutter when on.
    /// Wide enough for the longest label ("Parenthetical") at the caption size.
    static let gutterWidth: CGFloat = 96

    /// Whether the element-type gutter is drawn.
    var showsElementGutter = false {
        didSet { refreshGutter() }
    }

    /// Parsed lines for the current text, set by the editor's coordinator on
    /// every change. Used to label each laid-out paragraph by its element type.
    var parsedLines: [ParsedLine] = [] {
        didSet { refreshGutter() }
    }

    /// Labels collected during the in-progress viewport layout pass:
    /// the element name and the fragment's top Y in container coordinates.
    private var pendingLabels: [GutterOverlayView.Label] = []

    /// The overlay that paints the labels, created lazily the first time the
    /// gutter is actually shown so the feature costs nothing while off.
    private var overlay: GutterOverlayView?

    private func makeOverlayIfNeeded() -> GutterOverlayView {
        if let overlay { return overlay }
        let view = GutterOverlayView(frame: bounds)
        view.autoresizingMask = [.width, .height]
        view.originProvider = { [weak self] in self?.textContainerOrigin ?? .zero }
        view.gutterWidth = Self.gutterWidth
        addSubview(view)
        overlay = view
        return view
    }

    // MARK: - Viewport layout hooks (macOS 27)

    override func textViewportLayoutControllerWillLayout(_ controller: NSTextViewportLayoutController) {
        super.textViewportLayoutControllerWillLayout(controller)
        pendingLabels.removeAll(keepingCapacity: true)
    }

    override func textViewportLayoutController(_ controller: NSTextViewportLayoutController,
                                               configureRenderingSurfaceFor textLayoutFragment: NSTextLayoutFragment) {
        super.textViewportLayoutController(controller, configureRenderingSurfaceFor: textLayoutFragment)
        guard showsElementGutter, let name = label(for: textLayoutFragment) else { return }
        pendingLabels.append(.init(text: name, y: textLayoutFragment.layoutFragmentFrame.minY))
    }

    override func textViewportLayoutControllerDidLayout(_ controller: NSTextViewportLayoutController) {
        super.textViewportLayoutControllerDidLayout(controller)
        if showsElementGutter {
            makeOverlayIfNeeded().labels = pendingLabels
        } else {
            overlay?.labels = []
        }
    }

    // MARK: - Fragment → element label

    /// The element label for a layout fragment, or `nil` when the line has none
    /// (e.g. a blank line). `rangeInElement` is relative to the document origin,
    /// so its location maps straight onto the parser's UTF-16 offsets.
    private func label(for fragment: NSTextLayoutFragment) -> String? {
        guard let contentManager = textLayoutManager?.textContentManager else { return nil }
        let offset = contentManager.offset(from: contentManager.documentRange.location,
                                           to: fragment.rangeInElement.location)
        return element(atUTF16Offset: offset)?.displayName
    }

    /// The element whose line range contains `offset` (UTF-16). Lines are
    /// ordered and contiguous, so a linear scan is fine at screenplay scale.
    private func element(atUTF16Offset offset: Int) -> FountainElement? {
        parsedLines.first { $0.range.contains(offset) }?.element
    }

    /// Force the visible region to be re-collected and the overlay redrawn after
    /// the gutter is toggled or the parse changes. Invalidating the viewport
    /// layout re-runs the delegate hooks above for the on-screen fragments.
    private func refreshGutter() {
        if showsElementGutter {
            textLayoutManager?.textViewportLayoutController.layoutViewport()
        } else {
            overlay?.labels = []
        }
    }
}

/// A transparent, non-interactive overlay that paints the gutter labels above
/// the text view's glyph layers. It shares the text view's flipped coordinate
/// space (it is sized to the text view's bounds), so a label drawn at
/// `originY + fragmentY` lands beside its paragraph and scrolls with it.
private final class GutterOverlayView: NSView {

    struct Label {
        let text: String
        /// Top of the fragment in text-container coordinates.
        let y: CGFloat
    }

    var labels: [Label] = [] {
        didSet { needsDisplay = true }
    }

    /// Supplies the live `textContainerOrigin`, which offsets container-space
    /// fragment Ys into the view's coordinate space and locates the text margin.
    var originProvider: () -> NSPoint = { .zero }
    var gutterWidth: CGFloat = GutterTextView.gutterWidth

    /// Gap between a label's trailing edge and the text margin.
    private static let trailingGap: CGFloat = 8

    override var isFlipped: Bool { true }

    /// Stay transparent to clicks so the text view keeps full editing behaviour.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard !labels.isEmpty else { return }

        let origin = originProvider()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 9, weight: .medium),
            .foregroundColor: NSColor.tertiaryLabelColor,
        ]
        let trailingEdge = origin.x - Self.trailingGap

        for label in labels {
            let string = label.text as NSString
            let size = string.size(withAttributes: attributes)
            let x = trailingEdge - size.width
            guard x >= 0 else { continue }  // skip rather than overrun the margin
            string.draw(at: NSPoint(x: x, y: origin.y + label.y), withAttributes: attributes)
        }
    }
}
