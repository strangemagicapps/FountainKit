//
//  FountainEditor.swift
//  FountainUI
//
//  The public SwiftUI entry point for embedding a Fountain editor in a host
//  app. The host owns the editor's settings, including the font, and passes
//  them in; FountainUI stores nothing of its own.
//

import SwiftUI

/// A screenplay-formatted Fountain text editor.
///
/// Renders the bound text with screenplay typography in the given monospaced
/// font, and exposes caret control / reporting through `bridge`.
public struct FountainEditor: View {
    @Binding private var text: String
    private let bridge: EditorBridge
    private let highlightsSurtitledLines: Bool
    private let showsElementGutter: Bool
    private let gutterLabelStyle: GutterLabelStyle
    private let fontName: String
    private let layout: ScriptLayout
    private let marginMarks: [MarginMark]?

    /// The font family the editor uses when none is given: SF Mono, the
    /// system monospaced face.
    public static let defaultFontName = FontCatalog.systemMono

    /// - Parameters:
    ///   - text: The Fountain source to edit.
    ///   - bridge: Caret control / reporting channel.
    ///   - fontName: The monospaced font family to edit in, such as one chosen
    ///     with ``FountainFontPicker``. A family that isn't installed falls
    ///     back to SF Mono.
    ///   - layout: The column geometry of each element kind. The default,
    ///     ``ScriptLayout/screenplay``, lays the script out as a screenplay.
    ///     Pass ``ScriptLayout/stagePlay`` for wider dialogue.
    ///   - highlightsSurtitledLines: When `true`, lines that aren't surtitled
    ///     (everything but dialogue, lyrics, and display cues) are drawn at
    ///     reduced opacity, so the lines a performance would surtitle stand out.
    ///   - showsElementGutter: When `true`, a left gutter labels each paragraph
    ///     with its detected element type (Scene, Character, Parenthetical, …),
    ///     making the parser's per-line classification visible while writing.
    ///   - gutterLabelStyle: How the gutter labels each line — by name, by SF
    ///     Symbol, or both. Ignored when `showsElementGutter` is `false`.
    ///   - marginMarks: Marks to draw in the left margin, each beside the
    ///     paragraph that contains its location. Pass `nil` (the default) when
    ///     the host does not use marks. Any array, even an empty one, adds a
    ///     column for the marks to the left margin, so the text does not move
    ///     when marks come and go.
    public init(text: Binding<String>,
                bridge: EditorBridge,
                fontName: String = FountainEditor.defaultFontName,
                layout: ScriptLayout = .screenplay,
                highlightsSurtitledLines: Bool = false,
                showsElementGutter: Bool = false,
                gutterLabelStyle: GutterLabelStyle = .text,
                marginMarks: [MarginMark]? = nil) {
        self._text = text
        self.bridge = bridge
        self.fontName = fontName
        self.layout = layout
        self.highlightsSurtitledLines = highlightsSurtitledLines
        self.showsElementGutter = showsElementGutter
        self.gutterLabelStyle = gutterLabelStyle
        self.marginMarks = marginMarks
    }

    public var body: some View {
        FountainTextViewRepresentable(text: $text,
                                      fontName: fontName,
                                      layout: layout,
                                      highlightsSurtitledLines: highlightsSurtitledLines,
                                      showsElementGutter: showsElementGutter,
                                      gutterLabelStyle: gutterLabelStyle,
                                      marginMarks: marginMarks,
                                      bridge: bridge)
    }
}
