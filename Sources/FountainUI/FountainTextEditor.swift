//
//  FountainTextEditor.swift
//  FountainUI
//
//  An `NSViewRepresentable` wrapping `NSTextView` that edits Fountain plain
//  text while rendering it with screenplay typography. It stores the raw
//  Fountain string (the document's source of truth) and re-applies
//  `ScriptFormatter` styling after every edit so margins and emphasis track
//  the text live. The public entry point is `FountainEditor`.
//

import SwiftUI
import AppKit
import FountainKit

/// A two-way channel between SwiftUI views (e.g. the navigator) and the
/// underlying `NSTextView`: SwiftUI can jump the caret, and the editor reports
/// the caret's location back so the navigator can highlight the current
/// heading.
@MainActor
@Observable
public final class EditorBridge {
    /// Current caret offset (UTF-16), updated as the selection changes.
    public var caretLocation: Int = 0

    @ObservationIgnored fileprivate var scrollHandler: ((Int) -> Void)?
    @ObservationIgnored var undoCoalescingHandler: (() -> Void)?
    @ObservationIgnored var findHandler: ((NSTextFinder.Action) -> Void)?

    public init() {}

    /// Move the caret to `location`, scroll it into view and focus the editor.
    public func scroll(to location: Int) {
        scrollHandler?(location)
    }

    /// End the current run of typing as one undo step, so the next keystroke
    /// starts a new one.
    ///
    /// Call this each time the host saves the document, including autosaves.
    /// `NSTextView` merges continuous typing into a single undo step. Without
    /// a break, typing that continues after a save joins the step from before
    /// the save, so no new undo action is registered and the document is not
    /// marked as edited. AppKit's `NSDocument` does this for its own text
    /// views; a SwiftUI document host must do it itself, for example from its
    /// `snapshot(contentType:)`.
    public func breakUndoCoalescing() {
        undoCoalescingHandler?()
    }

    /// Perform a find action in the editor's find bar, such as
    /// `.showFindInterface`, `.nextMatch` or `.hideFindInterface`.
    ///
    /// Call this from the host's menu commands. It works wherever the keyboard
    /// focus is in the window, for example in the navigator.
    public func performFindAction(_ action: NSTextFinder.Action) {
        findHandler?(action)
    }
}

struct FountainTextViewRepresentable: NSViewRepresentable {
    @Binding var text: String

    /// The monospaced font family to render with (an app-wide preference).
    var fontName: String

    /// The column geometry of each element kind.
    var layout: ScriptLayout

    /// When `true`, non-surtitled lines are dimmed to spotlight the surtitled ones.
    var highlightsSurtitledLines: Bool

    /// When `true`, a left gutter labels each paragraph with its element type.
    var showsElementGutter: Bool

    /// How the gutter labels each line (name, icon, or both).
    var gutterLabelStyle: GutterLabelStyle

    /// The host's margin marks, or `nil` when the host does not use marks.
    var marginMarks: [MarginMark]?

    /// Bridge used by the navigator to move the cursor.
    var bridge: EditorBridge

    /// Editor point size for the base font.
    private let fontSize: CGFloat = 13

    /// Vertical text-container inset (matches the original layout).
    private let topInset: CGFloat = 28

    /// Left text-container inset: a narrow margin normally, widened to host the
    /// element-type gutter when it's shown — by however much the chosen label
    /// style needs.
    ///
    /// When the host uses margin marks, the inset also has a column for them
    /// at its left edge.
    private func leftInset(gutterOn: Bool, style: GutterLabelStyle, marksOn: Bool) -> CGFloat {
        (gutterOn ? GutterTextView.gutterWidth(for: style) : 48)
            + (marksOn ? MarginMarkOverlayView.columnWidth : 0)
    }

    /// The marks sorted by location, as the text view needs them.
    private var sortedMarginMarks: [MarginMark]? {
        marginMarks?.sorted { $0.location < $1.location }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeNSView(context: Context) -> NSScrollView {
        // Build the TextKit 2 stack explicitly so the document view is our
        // `GutterTextView` subclass — the macOS 27 viewport-layout hooks the
        // gutter relies on are only reachable by overriding them on the view.
        let contentStorage = NSTextContentStorage()
        let layoutManager = NSTextLayoutManager()
        contentStorage.addTextLayoutManager(layoutManager)
        let container = NSTextContainer(
            size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.textContainer = container

        let textView = GutterTextView(frame: .zero, textContainer: container)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                  height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.documentView = textView

        context.coordinator.textView = textView

        let font = FontCatalog.font(named: fontName, size: fontSize)
        context.coordinator.fontName = fontName
        context.coordinator.layout = layout
        context.coordinator.highlightsSurtitledLines = highlightsSurtitledLines
        context.coordinator.showsElementGutter = showsElementGutter
        context.coordinator.gutterLabelStyle = gutterLabelStyle
        context.coordinator.formatter = ScriptFormatter(
            baseFont: font, layout: layout,
            highlightsSurtitledLines: highlightsSurtitledLines)

        textView.delegate = context.coordinator
        textView.isRichText = true
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.usesFontPanel = false
        textView.allowsDocumentBackgroundColorChange = false

        // Fountain is plain text — keep the user's characters verbatim.
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false

        textView.font = font
        textView.textColor = .textColor
        textView.backgroundColor = .textBackgroundColor
        textView.textContainerInset = NSSize(
            width: leftInset(gutterOn: showsElementGutter, style: gutterLabelStyle,
                             marksOn: marginMarks != nil),
            height: topInset)

        textView.typingAttributes = [
            .font: font,
            .foregroundColor: NSColor.textColor,
        ]

        textView.string = text
        context.coordinator.syncedText = textView.string
        textView.gutterLabelStyle = gutterLabelStyle
        textView.showsElementGutter = showsElementGutter
        context.coordinator.restyle()
        textView.marginMarks = sortedMarginMarks

        // Let the navigator drive the caret through the bridge, and report the
        // caret's position back to the navigator for highlighting.
        context.coordinator.bridge = bridge
        bridge.scrollHandler = { [weak coordinator = context.coordinator] location in
            coordinator?.scroll(to: location)
        }
        bridge.undoCoalescingHandler = { [weak textView] in
            textView?.breakUndoCoalescing()
        }
        bridge.findHandler = { [weak coordinator = context.coordinator] action in
            coordinator?.performFindAction(action)
        }
        bridge.caretLocation = textView.selectedRange().location

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let textView = context.coordinator.textView else { return }

        // Toggle the element-type gutter, or restyle its labels: either changes
        // how wide the left inset must be, so resize it (with the correct origin
        // in place) before letting the text view repaint its labels.
        let gutterChanged = context.coordinator.showsElementGutter != showsElementGutter
        let styleChanged = context.coordinator.gutterLabelStyle != gutterLabelStyle
        let marksOnChanged = (textView.marginMarks != nil) != (marginMarks != nil)
        if gutterChanged || styleChanged || marksOnChanged {
            context.coordinator.showsElementGutter = showsElementGutter
            context.coordinator.gutterLabelStyle = gutterLabelStyle
            textView.textContainerInset = NSSize(
                width: leftInset(gutterOn: showsElementGutter, style: gutterLabelStyle,
                                 marksOn: marginMarks != nil),
                height: topInset)
            if styleChanged { textView.gutterLabelStyle = gutterLabelStyle }
            if gutterChanged { textView.showsElementGutter = showsElementGutter }
        }

        // Rebuild the formatter and restyle the document when the app-wide
        // font preference changes, the layout changes or the surtitled-line
        // highlight is toggled.
        let fontChanged = context.coordinator.fontName != fontName
        let layoutChanged = context.coordinator.layout != layout
        let highlightChanged = context.coordinator.highlightsSurtitledLines != highlightsSurtitledLines
        if fontChanged || layoutChanged || highlightChanged {
            let font = FontCatalog.font(named: fontName, size: fontSize)
            context.coordinator.fontName = fontName
            context.coordinator.layout = layout
            context.coordinator.highlightsSurtitledLines = highlightsSurtitledLines
            context.coordinator.formatter = ScriptFormatter(
                baseFont: font, layout: layout,
                highlightsSurtitledLines: highlightsSurtitledLines)
            if fontChanged {
                textView.font = font
                textView.typingAttributes = [
                    .font: font,
                    .foregroundColor: NSColor.textColor,
                ]
            }
            context.coordinator.restyle()
        }

        // Only overwrite when the document changed underneath us (e.g. a
        // revert or external load); never on our own edits, to preserve the
        // caret, selection and undo stack.
        if textView.string != text {
            textView.string = text
            context.coordinator.syncedText = textView.string
            context.coordinator.restyle()
        }

        textView.marginMarks = sortedMarginMarks
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        weak var textView: GutterTextView?
        var formatter: ScriptFormatter?
        var fontName: String?
        var layout: ScriptLayout?
        var highlightsSurtitledLines: Bool?
        var showsElementGutter: Bool?
        var gutterLabelStyle: GutterLabelStyle?
        var bridge: EditorBridge?

        /// The text the text view and the host last agreed on. If the text
        /// view's string differs, the text view changed without telling us.
        var syncedText: String

        init(text: Binding<String>) {
            self.text = text
            syncedText = text.wrappedValue
            super.init()
            for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(undoManagerDidChangeText), name: name, object: nil)
            }
        }

        func textDidChange(_ notification: Notification) {
            sendTextToHost()
        }

        /// Restyle the text view's text and pass it to the host.
        private func sendTextToHost() {
            guard let textView else { return }
            restyle()
            syncedText = textView.string
            text.wrappedValue = syncedText
        }

        /// Pass the text to the host after an undo or a redo. With TextKit 2,
        /// `NSTextView` changes its text then without calling
        /// `textDidChange(_:)`, so the host would keep the undone text.
        ///
        /// The window's undo manager also holds the host's own actions. Those
        /// leave the text view as it was, with text that may now be older than
        /// the host's, so it must not be sent.
        @objc private func undoManagerDidChangeText(_ notification: Notification) {
            guard let textView,
                  let undoManager = notification.object as? UndoManager,
                  undoManager === textView.undoManager,
                  textView.string != syncedText else { return }
            sendTextToHost()
        }

        /// Re-derive screenplay styling from the current text and apply it to
        /// the text storage in place, leaving caret/selection/undo untouched.
        /// The same parse also feeds the gutter's per-line labels.
        func restyle() {
            // Skip while the IME has marked text: re-setting attributes would
            // clobber the marked-text styling and can disrupt the composition.
            // Styling catches up on the textDidChange that fires once it commits
            // (no marked text), so nothing is lost.
            guard let textView,
                  let formatter,
                  let storage = textView.textStorage,
                  !textView.hasMarkedText() else { return }
            let source = textView.string
            let lines = FountainParser.parse(source)
            textView.parsedLines = lines
            AttributedStringStorageBridge.apply(
                formatter.attributedString(for: source, lines: lines), to: storage)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView else { return }
            bridge?.caretLocation = textView.selectedRange().location
        }

        /// Send `action` to the text view the way a Find menu item does: AppKit
        /// reads the action from the tag of the sender.
        func performFindAction(_ action: NSTextFinder.Action) {
            let sender = NSMenuItem()
            sender.tag = action.rawValue
            textView?.performTextFinderAction(sender)
        }

        /// Move the caret to `location`, scroll it into view, and focus the
        /// editor so the user can keep typing from the jumped-to heading.
        func scroll(to location: Int) {
            guard let textView else { return }
            let length = (textView.string as NSString).length
            let clamped = min(max(location, 0), length)
            let range = NSRange(location: clamped, length: 0)
            textView.setSelectedRange(range)
            textView.scrollRangeToVisible(range)
            textView.window?.makeFirstResponder(textView)
        }
    }
}
