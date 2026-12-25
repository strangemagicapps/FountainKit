//
//  ReplaceAllSelection.swift
//  FountainUI
//
//  Keeps the user's place when a Replace All is undone or redone. AppKit
//  selects everything from the first replacement to the last, or moves the
//  caret past the last one, which can be far from where the user was.
//

import AppKit

/// The parts of a text that one Replace All changes, with the function that
/// finds the same place in the text before and after it.
struct ReplacedRanges: Equatable {
    struct Replacement: Equatable {
        /// The range in the text before the replacement.
        var range: NSRange
        /// The UTF-16 length of the text that replaces it.
        var newLength: Int
    }

    /// The replacements in text order.
    let replacements: [Replacement]

    init(_ replacements: [Replacement]) {
        self.replacements = replacements.sorted { $0.range.location < $1.range.location }
    }

    /// The replacements that change the new text back.
    var inverse: ReplacedRanges {
        var shift = 0
        return ReplacedRanges(replacements.map { replacement in
            defer { shift += replacement.newLength - replacement.range.length }
            return Replacement(range: NSRange(location: replacement.range.location + shift, length: replacement.newLength),
                               newLength: replacement.range.length)
        })
    }

    /// The offset in the new text for `offset` in the old text. An offset
    /// inside a replaced part goes to its start; its end goes to the new end.
    func newOffset(for offset: Int) -> Int {
        var shift = 0
        for replacement in replacements {
            let range = replacement.range
            if offset <= range.location { break }
            if offset < range.upperBound { return range.location + shift }
            shift += replacement.newLength - range.length
        }
        return offset + shift
    }

    func newRange(for range: NSRange) -> NSRange {
        let start = newOffset(for: range.location)
        return NSRange(location: start, length: max(0, newOffset(for: range.upperBound) - start))
    }
}

/// Restores the selection of a text view after an undo or a redo of a
/// Replace All.
///
/// The undo action only notes which ranges change. The selection is set when
/// the undo manager has finished, because AppKit's own action in the same
/// group sets a selection too, before or after ours.
@MainActor
final class ReplaceAllSelection: NSObject {
    private weak var textView: NSTextView?
    private var selectionBefore: NSRange?
    private var pending: ReplacedRanges?

    init(textView: NSTextView) {
        self.textView = textView
        super.init()
        let center = NotificationCenter.default
        for name in [Notification.Name.NSUndoManagerWillUndoChange, .NSUndoManagerWillRedoChange] {
            center.addObserver(self, selector: #selector(undoManagerWillChangeText), name: name, object: nil)
        }
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            center.addObserver(self, selector: #selector(undoManagerDidChangeText), name: name, object: nil)
        }
    }

    /// Call this before the text view changes several ranges at once. Only
    /// Replace All does that.
    func willReplace(_ ranges: [NSRange], with strings: [String]) {
        guard let undoManager = textView?.undoManager,
              !undoManager.isUndoing, !undoManager.isRedoing,
              ranges.count == strings.count else { return }
        let replaced = ReplacedRanges(zip(ranges, strings).map {
            .init(range: $0, newLength: ($1 as NSString).length)
        })
        registerUndo(of: replaced, in: undoManager)
    }

    private func registerUndo(of replaced: ReplacedRanges, in undoManager: UndoManager) {
        undoManager.registerUndo(withTarget: self) { [weak undoManager] target in
            MainActor.assumeIsolated {
                target.pending = replaced.inverse
                // During an undo, this registers the redo, and the reverse.
                if let undoManager { target.registerUndo(of: replaced.inverse, in: undoManager) }
            }
        }
    }

    @objc private func undoManagerWillChangeText(_ notification: Notification) {
        guard let textView, notification.object as? UndoManager === textView.undoManager else { return }
        pending = nil
        selectionBefore = textView.selectedRange()
    }

    @objc private func undoManagerDidChangeText(_ notification: Notification) {
        guard let textView, notification.object as? UndoManager === textView.undoManager,
              let pending, let selectionBefore else { return }
        self.pending = nil
        let selection = pending.newRange(for: selectionBefore)
        guard selection.upperBound <= (textView.string as NSString).length else { return }
        textView.setSelectedRange(selection)
        textView.scrollRangeToVisible(selection)
    }
}
