//
//  GutterLabelStyle.swift
//  FountainUI
//
//  How the editor's element-type gutter labels each line: with the element's
//  short name, its SF Symbol, or both.
//

/// The presentation of the element-type gutter's per-line labels.
///
/// A `String` raw value, so a host app can persist the choice however it
/// stores its settings.
public enum GutterLabelStyle: String, CaseIterable, Sendable {
    /// The element's short name only (e.g. "Scene").
    case text
    /// The element's SF Symbol only.
    case icon
    /// The SF Symbol followed by the element's short name.
    case textAndIcon
}
