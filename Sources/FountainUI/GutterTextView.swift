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

    /// Width of the left text-container inset reserved for the gutter when on,
    /// sized to the chosen label style: just an icon needs little; a name (up to
    /// "Parenthetical" at the caption size) needs more; both need most.
    static func gutterWidth(for style: GutterLabelStyle) -> CGFloat {
        switch style {
        case .icon: 44
        case .text: 96
        case .textAndIcon: 124
        }
    }

    /// Whether the element-type gutter is drawn.
    var showsElementGutter = false {
        didSet { refreshGutter() }
    }

    /// How each line's label is drawn (name, icon, or both).
    var gutterLabelStyle: GutterLabelStyle = .text {
        didSet { refreshGutter() }
    }

    /// Parsed lines for the current text, set by the editor's coordinator on
    /// every change. Used to label each laid-out paragraph by its element type.
    var parsedLines: [ParsedLine] = [] {
        didSet { refreshGutter() }
    }

    /// The host's margin marks, sorted by location, or `nil` when the host
    /// does not use marks. While this is not `nil`, the left inset has a
    /// column for the marks.
    var marginMarks: [MarginMark]? {
        didSet {
            guard marginMarks != oldValue else { return }
            refreshMarginMarks()
        }
    }

    /// Mark placements collected during the in-progress viewport layout pass.
    private var pendingPlacements: [MarginMarkOverlayView.Placement] = []

    /// The overlay that draws the margin marks, created the first time the
    /// host passes marks.
    private var markOverlay: MarginMarkOverlayView?

    private func makeMarkOverlayIfNeeded() -> MarginMarkOverlayView {
        if let markOverlay { return markOverlay }
        let view = MarginMarkOverlayView(frame: bounds)
        view.autoresizingMask = [.width, .height]
        view.originProvider = { [weak self] in self?.textContainerOrigin ?? .zero }
        addSubview(view)
        markOverlay = view
        return view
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
        addSubview(view)
        overlay = view
        return view
    }

    // MARK: - Viewport layout hooks (macOS 27)

    override func textViewportLayoutControllerWillLayout(_ controller: NSTextViewportLayoutController) {
        super.textViewportLayoutControllerWillLayout(controller)
        pendingLabels.removeAll(keepingCapacity: true)
        pendingPlacements.removeAll(keepingCapacity: true)
    }

    override func textViewportLayoutController(_ controller: NSTextViewportLayoutController,
                                               configureRenderingSurfaceFor textLayoutFragment: NSTextLayoutFragment) {
        super.textViewportLayoutController(controller, configureRenderingSurfaceFor: textLayoutFragment)
        collectMarginMarks(for: textLayoutFragment)
        guard showsElementGutter,
              let element = element(for: textLayoutFragment),
              let name = element.displayName else { return }
        pendingLabels.append(.init(text: name,
                                   symbolName: element.systemImage,
                                   baselineY: baselineY(of: textLayoutFragment)))
    }

    override func textViewportLayoutControllerDidLayout(_ controller: NSTextViewportLayoutController) {
        super.textViewportLayoutControllerDidLayout(controller)
        if showsElementGutter {
            let overlay = makeOverlayIfNeeded()
            overlay.labelStyle = gutterLabelStyle
            overlay.labels = pendingLabels
        } else {
            overlay?.labels = []
        }
        if marginMarks != nil {
            makeMarkOverlayIfNeeded().placements = pendingPlacements
        }
    }

    // MARK: - Replace All

    /// Keeps the user's place when a Replace All is undone or redone.
    private lazy var replaceAllSelection = ReplaceAllSelection(textView: self)

    override func shouldChangeText(inRanges affectedRanges: [NSValue], replacementStrings: [String]?) -> Bool {
        let shouldChange = super.shouldChangeText(inRanges: affectedRanges, replacementStrings: replacementStrings)
        if shouldChange, allowsUndo, affectedRanges.count > 1, let replacementStrings {
            replaceAllSelection.willReplace(affectedRanges.map(\.rangeValue), with: replacementStrings)
        }
        return shouldChange
    }

    // MARK: - Margin marks

    /// Records the marks whose location is in the fragment's paragraph, as
    /// one placement beside its first line.
    private func collectMarginMarks(for fragment: NSTextLayoutFragment) {
        guard let marks = marginMarks, !marks.isEmpty,
              let contentManager = textLayoutManager?.textContentManager else { return }
        let start = contentManager.offset(from: contentManager.documentRange.location,
                                          to: fragment.rangeInElement.location)
        let end = contentManager.offset(from: contentManager.documentRange.location,
                                        to: fragment.rangeInElement.endLocation)
        // An empty last paragraph has no characters, but a mark at the end of
        // the text still belongs to it.
        let range = start..<max(end, start + 1)
        guard let (severity, message) = MarginMark.combined(MarginMark.marks(marks, in: range)) else { return }
        pendingPlacements.append(.init(severity: severity, message: message, midY: firstLineMidY(of: fragment)))
    }

    /// The vertical centre of a fragment's first line, in text-container
    /// coordinates.
    private func firstLineMidY(of fragment: NSTextLayoutFragment) -> CGFloat {
        let top = fragment.layoutFragmentFrame.minY
        guard let line = fragment.textLineFragments.first else { return top }
        return top + line.typographicBounds.midY
    }

    /// Re-collects the visible marks after the host changes them.
    private func refreshMarginMarks() {
        if marginMarks == nil {
            markOverlay?.placements = []
        } else {
            textLayoutManager?.textViewportLayoutController.layoutViewport()
        }
    }

    /// The marks are not views that AppKit can find on its own, so add them
    /// to the text view's accessibility children.
    override func accessibilityChildren() -> [Any]? {
        let marks = markOverlay?.accessibilityElements ?? []
        guard !marks.isEmpty else { return super.accessibilityChildren() }
        return (super.accessibilityChildren() ?? []) + marks
    }

    /// The baseline of a fragment's first line, in text-container coordinates,
    /// so the gutter label can sit on the same baseline as the paragraph's text
    /// rather than aligning its (smaller) cap height to the fragment's top.
    /// `glyphOrigin.y` is the baseline offset within the line fragment, whose own
    /// top is `typographicBounds.minY` relative to the layout fragment.
    private func baselineY(of fragment: NSTextLayoutFragment) -> CGFloat {
        let top = fragment.layoutFragmentFrame.minY
        guard let line = fragment.textLineFragments.first else { return top }
        return top + line.typographicBounds.minY + line.glyphOrigin.y
    }

    // MARK: - Fragment → element

    /// The parsed element for a layout fragment, or `nil` when none applies.
    /// `rangeInElement` is relative to the document origin, so its location maps
    /// straight onto the parser's UTF-16 offsets.
    private func element(for fragment: NSTextLayoutFragment) -> FountainElement? {
        guard let contentManager = textLayoutManager?.textContentManager else { return nil }
        let offset = contentManager.offset(from: contentManager.documentRange.location,
                                           to: fragment.rangeInElement.location)
        return element(atUTF16Offset: offset)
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
        let symbolName: String
        /// Baseline of the paragraph's first line, in text-container coordinates.
        let baselineY: CGFloat
    }

    var labels: [Label] = [] {
        didSet { needsDisplay = true }
    }

    /// How each label is rendered (name, icon, or both).
    var labelStyle: GutterLabelStyle = .text {
        didSet { if oldValue != labelStyle { needsDisplay = true } }
    }

    /// Supplies the live `textContainerOrigin`, which offsets container-space
    /// fragment Ys into the view's coordinate space and locates the text margin.
    var originProvider: () -> NSPoint = { .zero }

    /// Gap between a label's trailing edge and the text margin.
    private static let trailingGap: CGFloat = 8
    /// Gap between the icon and the name when both are shown.
    private static let iconNameGap: CGFloat = 4
    /// Point size of the gutter symbols — a touch larger than the 9pt name so
    /// the two read with similar weight.
    private static let iconPointSize: CGFloat = 10

    override var isFlipped: Bool { true }

    /// Stay transparent to clicks so the text view keeps full editing behaviour.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard !labels.isEmpty else { return }

        let origin = originProvider()
        let font = NSFont.monospacedSystemFont(ofSize: 9, weight: .medium)
        let color = NSColor.tertiaryLabelColor
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let trailingEdge = origin.x - Self.trailingGap

        for label in labels {
            // The paragraph's baseline in this view's (flipped) coordinates.
            let baseline = origin.y + label.baselineY

            switch labelStyle {
            case .text:
                draw(label.text, rightEdge: trailingEdge, baseline: baseline,
                     font: font, attributes: attributes)
            case .icon:
                draw(symbol: label.symbolName, rightEdge: trailingEdge,
                     baseline: baseline, font: font, color: color)
            case .textAndIcon:
                let textWidth = (label.text as NSString).size(withAttributes: attributes).width
                draw(label.text, rightEdge: trailingEdge, baseline: baseline,
                     font: font, attributes: attributes)
                draw(symbol: label.symbolName,
                     rightEdge: trailingEdge - textWidth - Self.iconNameGap,
                     baseline: baseline, font: font, color: color)
            }
        }
    }

    /// Draws `text` right-aligned to `rightEdge`, sitting on `baseline`.
    private func draw(_ text: String, rightEdge: CGFloat, baseline: CGFloat,
                      font: NSFont, attributes: [NSAttributedString.Key: Any]) {
        let string = text as NSString
        let width = string.size(withAttributes: attributes).width
        let x = rightEdge - width
        guard x >= 0 else { return }  // skip rather than overrun the margin
        // `draw(at:)` positions the text's top; offset up by the font's ascent
        // so its baseline lands on the paragraph's baseline.
        string.draw(at: NSPoint(x: x, y: baseline - font.ascender), withAttributes: attributes)
    }

    /// Draws the SF Symbol `name` right-aligned to `rightEdge`, vertically
    /// centred on the text's cap height so it aligns with the label baseline.
    private func draw(symbol name: String, rightEdge: CGFloat, baseline: CGFloat,
                      font: NSFont, color: NSColor) {
        guard let icon = Self.symbolImage(name, pointSize: Self.iconPointSize, color: color) else { return }
        let size = icon.size
        let x = rightEdge - size.width
        guard x >= 0 else { return }
        let centerY = baseline - font.capHeight / 2
        let rect = NSRect(x: x, y: centerY - size.height / 2, width: size.width, height: size.height)
        // `respectFlipped` keeps the symbol upright in this flipped view.
        icon.draw(in: rect, from: .zero, operation: .sourceOver,
                  fraction: 1, respectFlipped: true, hints: nil)
    }

    /// A `color`-tinted copy of an SF Symbol at the caption size. Filling with
    /// the colour and keeping it only where the symbol has coverage
    /// (`destinationIn`) gives `color.alpha × coverage` per pixel — exactly how
    /// the text glyphs are tinted, so icon and name read at the same strength.
    /// (A palette-colour configuration renders fainter; a `sourceAtop` tint over
    /// a drawn template renders darker.) Built per draw so it tracks light/dark.
    private static func symbolImage(_ name: String, pointSize: CGFloat, color: NSColor) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return nil }
        return NSImage(size: symbol.size, flipped: false) { rect in
            color.set()
            rect.fill()
            symbol.draw(in: rect, from: .zero, operation: .destinationIn, fraction: 1)
            return true
        }
    }
}
