# FountainKit

Swift packages for working with the [Fountain](https://fountain.io) screenplay
markup format on Apple platforms. Part of the Strange Magic bibliographic family.

The repository ships two library products from a single package:

| Product | Description | Dependencies |
| --- | --- | --- |
| **FountainKit** | A self-contained Fountain parser and screenplay model (parsing, scene/section outline). No third-party dependencies. | — |
| **FountainUI** | SwiftUI building blocks for editing and rendering Fountain — a fixed-width script editor, scene/section navigator, font catalog, and script formatter. | `FountainKit`, [Defaults](https://github.com/sindresorhus/Defaults) |

## Requirements

- macOS 27+
- Swift 6.4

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

```swift
.package(url: "https://github.com/strangemagicapps/FountainKit", from: "0.1.0"),
```

Then depend on whichever product you need:

```swift
.product(name: "FountainKit", package: "FountainKit"), // parser + model only
.product(name: "FountainUI", package: "FountainKit"),  // SwiftUI editor/renderer
```

In Xcode, add the package via **File ▸ Add Package Dependencies…** using the same
URL and select the products you want.

## License

[MIT](LICENSE) © Scott Matthewman
