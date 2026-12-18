//
//  FountainFontPicker.swift
//  FountainUI
//
//  A menu of the installed monospaced font families, for choosing the
//  editor font. The host app owns and stores the selection.
//

import SwiftUI

/// A menu picker listing every installed monospaced font family, SF Mono
/// first. Bind it to wherever the host app keeps its editor font, and pass the
/// same value to ``FountainEditor``'s `fontName`. Drop it into a toolbar.
public struct FountainFontPicker: View {
    @Binding private var selection: String

    /// - Parameter selection: The chosen family's name, such as an
    ///   `@AppStorage` value whose default is ``FountainEditor/defaultFontName``.
    public init(selection: Binding<String>) {
        self._selection = selection
    }

    public var body: some View {
        Picker("Editor Font", selection: $selection) {
            ForEach(FontCatalog.monospacedFamilies, id: \.self) { name in
                Text(name).tag(name)
            }
        }
        .pickerStyle(.menu)
        .help("Choose the monospaced editor font")
    }
}
