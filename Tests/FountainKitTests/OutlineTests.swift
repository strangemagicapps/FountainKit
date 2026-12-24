//
//  OutlineTests.swift
//  FountainKitTests
//
//  Tests for the navigator outline extraction.
//

import Testing
@testable import FountainKit

struct OutlineTests {

    @Test func collectsSceneHeadingsAndSectionsInOrder() {
        let text = """
        # Act One

        INT. HOUSE - DAY

        Some action.

        ## A Sequence

        EXT. GARDEN - NIGHT
        """
        let outline = FountainParser.outline(from: text)
        #expect(outline.map(\.title) == [
            "Act One", "INT. HOUSE - DAY", "A Sequence", "EXT. GARDEN - NIGHT",
        ])
        #expect(outline.map(\.kind) == [
            .section(level: 1), .scene, .section(level: 2), .scene,
        ])
    }

    @Test(arguments: ["1", "1A", "1a", "A1", "I-1-A", "1.", "110A"])
    func sceneNumberIsTakenOffTheTitle(number: String) {
        let outline = FountainParser.outline(from: "INT. HOUSE - DAY #\(number)#")
        #expect(outline.first?.title == "INT. HOUSE - DAY")
        #expect(outline.first?.sceneNumber == number)
    }

    @Test func forcedSceneHeadingWithANumber() {
        let outline = FountainParser.outline(from: ".A SECRET ROOM #12#")
        #expect(outline.first?.title == "A SECRET ROOM")
        #expect(outline.first?.sceneNumber == "12")
    }

    @Test func onlyAWholeNumberAtTheEndIsASceneNumber() {
        for heading in ["INT. HOUSE #1# - DAY", "INT. HOUSE - DAY #1 A#", "INT. HOUSE - DAY #1",
                        "INT. HOUSE - DAY ##"] {
            let outline = FountainParser.outline(from: heading)
            #expect(outline.first?.title == heading, "\(heading)")
            #expect(outline.first?.sceneNumber == nil, "\(heading)")
        }
    }

    @Test func sectionsHaveNoSceneNumber() {
        #expect(FountainParser.outline(from: "# Act One #1#").first?.sceneNumber == nil)
    }

    @Test func hiddenTextIsLeftOutOfTitles() {
        let outline = FountainParser.outline(from: "INT. HOUSE - DAY /* or NIGHT? */\n\n# Act /* One */ Two")
        #expect(outline.map(\.title) == ["INT. HOUSE - DAY", "Act  Two"])
    }

    @Test func forcedSceneHeadingTitleHasPeriodStripped() {
        let outline = FountainParser.outline(from: ".A SECRET ROOM")
        #expect(outline.count == 1)
        #expect(outline.first?.title == "A SECRET ROOM")
        #expect(outline.first?.isScene == true)
    }

    @Test func locationsPointAtTheHeadingStart() {
        let text = "Action.\n\nINT. HOUSE - DAY\n"
        let outline = FountainParser.outline(from: text)
        // "Action.\n\n" is nine UTF-16 units.
        #expect(outline.first?.location == 9)
        #expect(outline.first.map { text[utf16: $0.location..<($0.location + 16)] }
                == "INT. HOUSE - DAY")
    }

    @Test func documentWithNoHeadingsYieldsEmptyOutline() {
        #expect(FountainParser.outline(from: "Just some action prose.\n").isEmpty)
    }

    @Test func sectionIndentLevels() {
        let outline = FountainParser.outline(from: "# One\n\n### Three\n")
        #expect(outline.map(\.indentLevel) == [0, 2])
    }

    // MARK: - Current heading (caret highlighting)

    private var sampleOutline: [OutlineItem] {
        // Headings at locations 0, 100, 200.
        [
            OutlineItem(location: 0, title: "A", kind: .scene),
            OutlineItem(location: 100, title: "B", kind: .scene),
            OutlineItem(location: 200, title: "C", kind: .scene),
        ]
    }

    @Test func currentHeadingIsTheLastOneAtOrBeforeCaret() {
        let outline = sampleOutline
        #expect(outline.currentHeadingID(forCaretAt: 0) == 0)
        #expect(outline.currentHeadingID(forCaretAt: 50) == 0)
        #expect(outline.currentHeadingID(forCaretAt: 100) == 100)
        #expect(outline.currentHeadingID(forCaretAt: 150) == 100)
        #expect(outline.currentHeadingID(forCaretAt: 9999) == 200)
    }

    @Test func caretBeforeFirstHeadingHasNoCurrentHeading() {
        let outline = [OutlineItem(location: 10, title: "A", kind: .scene)]
        #expect(outline.currentHeadingID(forCaretAt: 5) == nil)
    }

    @Test func emptyOutlineHasNoCurrentHeading() {
        #expect([OutlineItem]().currentHeadingID(forCaretAt: 42) == nil)
    }
}
