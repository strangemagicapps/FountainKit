# FountainKit

Swift packages for working with the [Fountain](https://fountain.io) screenplay
markup format on Apple platforms. Part of the Strange Magic bibliographic family.

The repository ships two library products from a single package:

| Product | Description | Dependencies |
| --- | --- | --- |
| **FountainKit** | A self-contained Fountain parser and screenplay model (parsing, scene/section outline). No third-party dependencies. | — |
| **FountainUI** | SwiftUI building blocks for editing and rendering Fountain — a fixed-width script editor, scene/section navigator, font catalog, and script formatter. | `FountainKit` |

## Requirements

- macOS 27+
- Swift 6.4

## Editor font

`FountainEditor` doesn't store any settings. The host app keeps the chosen
font family and passes it in, for example with `@AppStorage`.
`FountainFontPicker` lists the installed monospaced families:

```swift
@AppStorage("editorFont") private var fontName = FountainEditor.defaultFontName

var body: some View {
    FountainEditor(text: $text, bridge: bridge, fontName: fontName)
        .toolbar { FountainFontPicker(selection: $fontName) }
}
```

## Element-type gutter

`FountainEditor` can label each paragraph with the element type the parser
detected for it (Scene, Character, Parenthetical, …) in a left-hand gutter. It
is off by default; pass `showsElementGutter: true` to turn it on:

```swift
FountainEditor(text: $text,
               bridge: EditorBridge(),
               showsElementGutter: true)
```

Each label can be the element's name (the default), its SF Symbol, or both.
The gutter widens to fit the choice:

```swift
FountainEditor(text: $text,
               bridge: EditorBridge(),
               showsElementGutter: true,
               gutterLabelStyle: .textAndIcon)  // or .text, .icon
```

## Installation

Add the package to your `Package.swift`:

<!-- x-release-please-start-version -->
```swift
.package(url: "https://github.com/strangemagicapps/FountainKit", from: "0.2.0"),
```
<!-- x-release-please-end -->

Then depend on whichever product you need:

```swift
.product(name: "FountainKit", package: "FountainKit"), // parser + model only
.product(name: "FountainUI", package: "FountainKit"),  // SwiftUI editor/renderer
```

In Xcode, add the package via **File ▸ Add Package Dependencies…** using the same
URL and select the products you want.

## Contributing

Pull requests are squash-merged, and the PR title becomes the commit message
on `main`. [release-please](https://github.com/googleapis/release-please)
reads those messages to choose the next version and write `CHANGELOG.md`, so
every PR title must be a [Conventional Commit](https://www.conventionalcommits.org):

- `feat: …` for new features (a minor release)
- `fix: …` for bug fixes (a patch release)
- `feat!: …`, or a `BREAKING CHANGE:` footer in the PR description, for
  changes that break existing code. Before 1.0 these bump the minor version.
- `docs:`, `test:`, `refactor:`, `ci:` and `chore:` for changes that need no
  release note.

A check on each PR enforces the title. A PR that makes several changes can
list them in its description between `BEGIN_COMMIT_OVERRIDE` and
`END_COMMIT_OVERRIDE`, one Conventional Commit per line. release-please uses
that list in place of the title.

Releases are cut by merging the release PR that release-please keeps open.
That tags the version (as `X.Y.Z`, with no `v`) and publishes a GitHub release.

## License

[MIT](LICENSE) © Scott Matthewman
