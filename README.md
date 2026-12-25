# FountainKit

Swift packages for working with the [Fountain](https://fountain.io) screenplay
markup format on Apple platforms. Part of the Strange Magic bibliographic family.

The repository ships two library products from a single package:

| Product | Description | Dependencies |
| --- | --- | --- |
| **FountainKit** | A self-contained Fountain parser, model and writer: line classification, elements with their text, speeches, notes, the scene/section outline, and writing elements back as Fountain. Pure Swift, with no Foundation import. | — |
| **FountainUI** | SwiftUI building blocks for editing and rendering Fountain — a fixed-width script editor, scene/section navigator, font catalog, and script formatter. | `FountainKit` |

## Requirements

- macOS 27+
- Swift 6.4

## Parsing

`FountainParser.parse(_:)` classifies every line. Each `ParsedLine` has its
element type and its range in the source, in UTF-16 offsets so it lines up
with `NSTextStorage`:

```swift
let lines = FountainParser.parse(script)
lines.map(\.element)   // [.sceneHeading, .empty, .character, .dialogue, …]
```

`FountainParser.elements(from:)` gives the elements with their text: each
line's content without the markers that only set its kind (`@`, `!`, `.`,
`>`, `~`, `#`, `=`), and with consecutive action lines joined into one
paragraph. Action keeps its leading indentation, with each tab as four
spaces, as the spec says. A scene heading's number, as in `INT. HOUSE - DAY #1A#`, is taken
off its text into `sceneNumber`. `FountainParser.outline(from:)` lists the
scene headings and sections, for a navigator. A character cue's
dual-dialogue `^` is taken off its text into `isDualDialogue`, which
`Speech` has too; a dual speech pairs with the speech just before it.

### Cues and square brackets

A line wholly in brackets is a parenthetical inside dialogue, and a display
cue (`.cue`) on its own, such as a sound effect. Square brackets work the
same as round ones, as theatre scripts often use them. A character cue's
extension can use either kind:

```fountain
[THUNDER]

HEDDA [V.O.]
Is there tea?
[she pauses]
There is never any tea.
```

### Notes

Fountain notes, `[[…]]`, are never performed or printed. A line holding only
notes is a `.note`. Every line carries its notes, on their own line or inside
another, in `ParsedLine.notes`, each with its text and range. FountainKit
gives the text no meaning; conventions such as `[[caption: break]]` are for
the app to read. A note must open and close on the same line.

### Speeches

`FountainParser.speeches(from:)` groups each character cue with the dialogue,
parenthetical, lyric and note lines under it:

```swift
for speech in FountainParser.speeches(from: script) {
    speech.speaker        // "HEDDA", without @, ^ or (V.O.)
    speech.lines          // every line of the speech
    speech.spokenLines    // just dialogue and lyrics
}
```

A display cue such as `(THUNDER)` between speeches belongs to neither.

## Writing Fountain

`FountainWriter.write(_:)` turns elements back into Fountain text, for export,
copy and paste, and test fixtures:

```swift
let elements = FountainParser.elements(from: script)
let fountain = FountainWriter.write(elements)
```

Elements are separated by blank lines, except inside a dialogue block, the
title page and a run of lyrics. A forcing marker (`@`, `!`, `.`, `>`) is added
only where the text would otherwise be read as a different element. Parsing
the written text gives the same elements, text and speeches. The writer
doesn't reproduce a document as it was typed, so an editing app should save
the text the user typed.

## Fountain compatibility

FountainKit follows the [Fountain syntax](https://fountain.io/syntax), with
a few additions and some parts not yet supported.

Text in a boneyard, `/* … */`, is hidden, across any number of lines,
blank ones included. FountainKit reads the script as though it weren't
there: a line wholly inside one is a `.boneyard` line that neither ends a
speech nor counts as a blank line, and `ParsedLine.boneyardRanges` gives
the hidden part of any line. Hidden text is left out of elements, speeches
and the outline, so `FountainWriter` doesn't write it. A `/*` with no `*/`
after it is ordinary text.

A note can span several lines, but not a blank line. A blank line inside a
speech or a note must be exactly two spaces, as the spec says. A line with
one space, three spaces or a tab ends the speech or note, as an empty line
does.

### Additions

- **Square brackets** work as round ones do: `[she pauses]` is a
  parenthetical, and `HEDDA [V.O.]` is a character cue with an extension.
- **Display cues.** A line wholly in brackets outside dialogue, such as
  `(THUNDER)`, is a `.cue` rather than action. Theatre scripts use these
  for sound effects and other non-verbal moments.
- **A heading without a blank line after it is action.** The spec wants a
  blank line before and after a scene heading. Read literally, an uppercase
  `INT. HOUSE - DAY` with text straight below it would be a character cue,
  so FountainKit never reads a line that starts like a heading as a cue.
- **Lyrics inside dialogue.** A `~` line under a character cue keeps the
  speech going, so a line spoken after a sung one is still dialogue. The
  spec doesn't say either way.

### Not yet supported

| Spec feature | What FountainKit does now | Issue |
| --- | --- | --- |
| Title page keys and values | Lines are marked as title page but not split into keys and values | [#32](https://github.com/strangemagicapps/FountainKit/issues/32) |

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

## Stage play layout

By default `FountainEditor` lays the script out as a screenplay, with
dialogue in a block 35 characters wide. A stage play's dialogue, and verse
especially, needs more of the line. Pass `layout: .stagePlay` to widen
dialogue to 50 characters (columns 10 to 60) and parentheticals to columns 10
to 55. Other elements keep their screenplay columns:

```swift
FountainEditor(text: $text,
               bridge: bridge,
               layout: .stagePlay)  // or .screenplay, the default
```

## Saving and undo

`NSTextView` merges a continuous run of typing into one undo step. If the
user saves and then keeps typing without moving the caret, the new typing
joins the step from before the save. No new undo action is registered, so a
document host never sees the document as edited, and autosave does not run.

Call `EditorBridge.breakUndoCoalescing()` each time the document is saved,
including autosaves. In a SwiftUI `Document`, `snapshot(contentType:)` runs on
the main actor at every save, so it is a good place to call it.

After an undo or a redo, the editor passes its text to your `text` binding. An
undo of your own action, in the same undo manager, doesn't touch the binding.

## Find

The editor has the standard macOS find bar, with incremental search. SwiftUI
doesn't add a Find menu by itself, so add your own commands and call
`EditorBridge.performFindAction(_:)`:

```swift
Button("Find…") { bridge.performFindAction(.showFindInterface) }
    .keyboardShortcut("f")
Button("Find Next") { bridge.performFindAction(.nextMatch) }
    .keyboardShortcut("g")
```

The find bar always has a Replace checkbox. Replace All is one undo step.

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

## Margin marks

A host app can put marks in the editor's left margin, for example to flag
problems that its own checks found in the script. Each `MarginMark` has a
UTF-16 offset in the text, a message and a severity (`.note`, `.warning` or
`.error`). The editor draws the mark's symbol beside the paragraph that
contains the offset:

```swift
FountainEditor(text: $text,
               bridge: bridge,
               marginMarks: [
                   MarginMark(id: "long-line", location: 120,
                              message: "This line does not fit on one caption."),
               ])
```

- Pointing at a mark shows its message in a tooltip. Clicking it shows the
  message in a popover. VoiceOver reads each mark as a button.
- When several marks fall in one paragraph, the editor draws one symbol for
  the most severe mark, and shows all the messages.
- `marginMarks` defaults to `nil`, which leaves the margin as it was. Any
  array, even an empty one, adds a column for the marks to the left margin,
  so the text does not move when marks come and go.
- The editor does not move marks while the user types. Recompute them from
  the new text and pass them in again.

## Installation

Add the package to your `Package.swift`:

<!-- x-release-please-start-version -->
```swift
.package(url: "https://github.com/strangemagicapps/FountainKit", from: "0.5.0"),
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
