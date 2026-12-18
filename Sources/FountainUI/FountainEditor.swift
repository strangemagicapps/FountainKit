//
//  FountainEditor.swift
//  FountainUI
//
//  Public SwiftUI entry points for embedding a Fountain editor and its font
//  control in a host app. Both read the app-wide monospace-font preference
//  (persisted via Defaults) so the host doesn't need to know about fonts.
//

import SwiftUI
import Defaults

/// A screenplay-formatted Fountain text editor.
///
/// Renders the bound text with screenplay typography in the app-wide
/// monospace font, and exposes caret control / reporting through `bridge`.
public struct FountainEditor: View {
    @Binding private var text: String
    private let bridge: EditorBridge
    private let highlightsSurtitledLines: Bool
    private let showsElementGutter: Bool
    private let gutterLabelStyle: GutterLabelStyle
    @Default(.monospaceFontName) private var fontName

    /// - Parameters:
    ///   - text: The Fountain source to edit.
    ///   - bridge: Caret control / reporting channel.
    ///   - highlightsSurtitledLines: When `true`, lines that aren't surtitled
    ///     (everything but dialogue, lyrics, and display cues) are drawn at
    ///     reduced opacity, so the lines a performance would surtitle stand out.
    ///   - showsElementGutter: When `true`, a left gutter labels each paragraph
    ///     with its detected element type (Scene, Character, Parenthetical, …),
    ///     making the parser's per-line classification visible while writing.
    ///   - gutterLabelStyle: How the gutter labels each line — by name, by SF
    ///     Symbol, or both. Ignored when `showsElementGutter` is `false`.
    public init(text: Binding<String>,
                bridge: EditorBridge,
                highlightsSurtitledLines: Bool = false,
                showsElementGutter: Bool = false,
                gutterLabelStyle: GutterLabelStyle = .text) {
        self._text = text
        self.bridge = bridge
        self.highlightsSurtitledLines = highlightsSurtitledLines
        self.showsElementGutter = showsElementGutter
        self.gutterLabelStyle = gutterLabelStyle
    }

    public var body: some View {
        FountainTextViewRepresentable(text: $text,
                                      fontName: fontName,
                                      highlightsSurtitledLines: highlightsSurtitledLines,
                                      showsElementGutter: showsElementGutter,
                                      gutterLabelStyle: gutterLabelStyle,
                                      bridge: bridge)
    }
}

/// A menu picker for the app-wide editor font, listing every installed
/// monospaced family with SF Mono as the default. Drop it into a toolbar.
public struct FountainFontPicker: View {
    @Default(.monospaceFontName) private var fontName

    public init() {}

    public var body: some View {
        Picker("Editor Font", selection: $fontName) {
            ForEach(FontCatalog.monospacedFamilies, id: \.self) { name in
                Text(name).tag(name)
            }
        }
        .pickerStyle(.menu)
        .help("Choose the monospaced editor font (applies to all documents)")
    }
}
