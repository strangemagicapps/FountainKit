//
//  MarginMark.swift
//  FountainUI
//
//  A mark that the host app puts in the editor's left margin, beside one
//  line, for example to flag a problem that the host found in that line.
//

/// A mark in the left margin of a ``FountainEditor``, beside one paragraph.
///
/// The host app makes the marks, for example from its own checks of the
/// script, and passes them to the editor. The editor draws a symbol for each
/// mark beside the paragraph that contains ``location``. When the user points
/// to the symbol, a tooltip shows ``message``. When the user clicks it, a
/// popover shows the message. VoiceOver reads each mark as a button.
///
/// When several marks fall in one paragraph, the editor draws one symbol for
/// the most severe mark and shows all their messages.
public struct MarginMark: Hashable, Sendable, Identifiable {
    /// How serious a mark is. The severity sets the symbol and its colour.
    public enum Severity: Int, Hashable, Sendable, Comparable {
        /// Information only: a grey information symbol.
        case note
        /// A possible problem: a yellow warning triangle.
        case warning
        /// A problem: a red octagon.
        case error

        public static func < (lhs: Severity, rhs: Severity) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        /// The SF Symbol that the editor draws.
        var symbolName: String {
            switch self {
            case .note: "info.circle.fill"
            case .warning: "exclamationmark.triangle.fill"
            case .error: "xmark.octagon.fill"
            }
        }
    }

    /// An identifier that the host chooses.
    public var id: String

    /// A UTF-16 offset in the editor's text. The mark sits beside the
    /// paragraph that contains this offset.
    public var location: Int

    /// The text that the tooltip and the popover show.
    public var message: String

    /// How serious the mark is.
    public var severity: Severity

    public init(id: String, location: Int, message: String, severity: Severity = .warning) {
        self.id = id
        self.location = location
        self.message = message
        self.severity = severity
    }
}

extension MarginMark {
    /// The marks of `marks` whose location is in `range`. `marks` must be
    /// sorted by location.
    static func marks(_ marks: [MarginMark], in range: Range<Int>) -> ArraySlice<MarginMark> {
        let start = marks.partitionPoint { $0.location >= range.lowerBound }
        let end = marks[start...].partitionPoint { $0.location >= range.upperBound }
        return marks[start..<end]
    }

    /// The most severe severity of `marks`, and their messages, one per line,
    /// in order.
    static func combined(_ marks: some Collection<MarginMark>) -> (severity: Severity, message: String)? {
        guard let severity = marks.map(\.severity).max() else { return nil }
        return (severity, marks.map(\.message).joined(separator: "\n"))
    }
}

private extension Collection {
    /// The index of the first element for which `predicate` is true. The
    /// predicate must be false for a prefix of the collection and true for
    /// the rest.
    func partitionPoint(where predicate: (Element) -> Bool) -> Index {
        var low = startIndex
        var count = self.count
        while count > 0 {
            let half = count / 2
            let middle = index(low, offsetBy: half)
            if predicate(self[middle]) {
                count = half
            } else {
                low = index(after: middle)
                count -= half + 1
            }
        }
        return low
    }
}
