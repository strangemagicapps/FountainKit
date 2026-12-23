//
//  ScriptLayout.swift
//  FountainUI
//
//  The column geometry the editor lays a script out with: where each kind of
//  element starts and ends on the line.
//

import CoreGraphics

/// The columns of a ``FountainEditor``'s script layout.
///
/// Each column is a number of character widths from the action (left) margin.
/// Scene headings, transitions, centred text, notes and the other action-width
/// elements use the action columns. Lyrics use the dialogue columns.
///
/// Use ``screenplay`` for a screenplay and ``stagePlay`` for a stage play,
/// whose dialogue, and verse especially, needs more of the line.
public struct ScriptLayout: Hashable, Sendable {
    /// The right edge of action and of the other action-width elements.
    public let actionRight: CGFloat
    /// The left edge of a character cue. Its right edge is ``actionRight``.
    public let characterLeft: CGFloat
    /// The left edge of a parenthetical.
    public let parentheticalLeft: CGFloat
    /// The right edge of a parenthetical.
    public let parentheticalRight: CGFloat
    /// The left edge of dialogue and lyrics.
    public let dialogueLeft: CGFloat
    /// The right edge of dialogue and lyrics.
    public let dialogueRight: CGFloat

    /// The layout of a US screenplay page. Dialogue is a block 35 characters
    /// wide, from column 10 to column 45.
    ///
    ///     Element        left   right
    ///     action            0      60
    ///     character        22      60
    ///     parenthetical    16      45
    ///     dialogue         10      45
    public static let screenplay = ScriptLayout(
        actionRight: 60, characterLeft: 22,
        parentheticalLeft: 16, parentheticalRight: 45,
        dialogueLeft: 10, dialogueRight: 45)

    /// The layout of a stage play. Dialogue is 50 characters wide, from
    /// column 10 to column 60, so most lines of verse fit on one line.
    /// Other elements keep their ``screenplay`` columns.
    ///
    ///     Element        left   right
    ///     action            0      60
    ///     character        22      60
    ///     parenthetical    10      55
    ///     dialogue         10      60
    public static let stagePlay = ScriptLayout(
        actionRight: 60, characterLeft: 22,
        parentheticalLeft: 10, parentheticalRight: 55,
        dialogueLeft: 10, dialogueRight: 60)
}
