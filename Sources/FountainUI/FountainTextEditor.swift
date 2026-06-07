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

    public init() {}

    /// Move the caret to `location`, scroll it into view and focus the editor.
    public func scroll(to location: Int) {
        scrollHandler?(location)
    }
}

struct FountainTextViewRepresentable: NSViewRepresentable {
    @Binding var text: String

    /// The monospaced font family to render with (an app-wide preference).
    var fontName: String

    /// When `true`, non-surtitled lines are dimmed to spotlight the surtitled ones.
    var highlightsSurtitledLines: Bool

    /// Bridge used by the navigator to move the cursor.
    var bridge: EditorBridge

    /// Editor point size for the base font.
    private let fontSize: CGFloat = 13

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true

        guard let textView = scrollView.documentView as? NSTextView else {
            return scrollView
        }
        context.coordinator.textView = textView

        let font = FontCatalog.font(named: fontName, size: fontSize)
        context.coordinator.fontName = fontName
        context.coordinator.highlightsSurtitledLines = highlightsSurtitledLines
        context.coordinator.formatter = ScriptFormatter(
            baseFont: font, highlightsSurtitledLines: highlightsSurtitledLines)

        textView.delegate = context.coordinator
        textView.isRichText = true
        textView.allowsUndo = true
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
        textView.textContainerInset = NSSize(width: 48, height: 28)

        // The view fills the available width; per-paragraph `tailIndent`
        // values keep each element within its screenplay column.
        textView.textContainer?.widthTracksTextView = true

        textView.typingAttributes = [
            .font: font,
            .foregroundColor: NSColor.textColor,
        ]

        textView.string = text
        context.coordinator.restyle()

        // Let the navigator drive the caret through the bridge, and report the
        // caret's position back to the navigator for highlighting.
        context.coordinator.bridge = bridge
        bridge.scrollHandler = { [weak coordinator = context.coordinator] location in
            coordinator?.scroll(to: location)
        }
        bridge.caretLocation = textView.selectedRange().location

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let textView = context.coordinator.textView else { return }

        // Rebuild the formatter and restyle the document when the app-wide
        // font preference changes or the surtitled-line highlight is toggled.
        let fontChanged = context.coordinator.fontName != fontName
        let highlightChanged = context.coordinator.highlightsSurtitledLines != highlightsSurtitledLines
        if fontChanged || highlightChanged {
            let font = FontCatalog.font(named: fontName, size: fontSize)
            context.coordinator.fontName = fontName
            context.coordinator.highlightsSurtitledLines = highlightsSurtitledLines
            context.coordinator.formatter = ScriptFormatter(
                baseFont: font, highlightsSurtitledLines: highlightsSurtitledLines)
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
            context.coordinator.restyle()
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        weak var textView: NSTextView?
        var formatter: ScriptFormatter?
        var fontName: String?
        var highlightsSurtitledLines: Bool?
        var bridge: EditorBridge?

        init(text: Binding<String>) {
            self.text = text
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            restyle()
            text.wrappedValue = textView.string
        }

        /// Re-derive screenplay styling from the current text and apply it to
        /// the text storage in place, leaving caret/selection/undo untouched.
        func restyle() {
            guard let textView,
                  let formatter,
                  let storage = textView.textStorage else { return }
            // Don't re-style mid-composition: re-setting attributes would clobber
            // the IME's marked-text styling and can disrupt the input. Styling
            // catches up on the textDidChange that fires once the composition
            // commits (no marked text), so nothing is lost.
            guard !textView.hasMarkedText() else { return }
            AttributedStringStorageBridge.apply(formatter.attributedString(for: textView.string),
                                                to: storage)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView else { return }
            bridge?.caretLocation = textView.selectedRange().location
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
