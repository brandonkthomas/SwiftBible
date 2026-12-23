//
//  ReaderRegressionUITests.swift
//  SwiftBibleUITests
//

import XCTest

/// Regression tests for the Reader bugs fixed after v1.0.1: the highlight popover, the passage
/// picker sheet, scrolling to a selection opened from Saved, swiping Saved cards, footnote taps, and
/// scrolling speed
///
/// Run on an iOS 26.3 Simulator AND an iOS 27 Simulator: most of these bugs appeared on one only.
///
/// Launches with `-uiTestFixtures`, so these tests make no YouVersion requests and may save
/// highlights. The app's fixture mode must provide:
/// - Fake Bible content: the Reader opens Genesis 1 (NIV), and "Next Chapter" leads to Genesis 2
/// - Genesis 1: 3 paragraphs; verse N's text is "Line N of the first fixture chapter."
///   (proves fixture mode is on; real Genesis 1 shares text with the default fake passage)
/// - Genesis 2: 64 one-line poetry paragraphs; paragraph N holds verse N, whose text is
///   "Line N of the long fixture chapter."
/// - A footnote on Genesis 2:3 whose text is "Fixture footnote for verse three."
/// - An in-memory library holding one yellow highlight on Genesis 2:60
/// - No tips, no iCloud
@MainActor
final class ReaderRegressionUITests: XCTestCase {

    // MARK: Properties (Private)

    private var app: XCUIApplication!

    /// The highlight popover's color buttons, left to right
    private static let swatchLabels = ["Add Yellow Highlight",
                                       "Add Green Highlight",
                                       "Add Blue Highlight",
                                       "Add Pink Highlight",
                                       "Add Purple Highlight"]

    // MARK: Setup

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDown() async throws {
        app.terminate()
    }

    // MARK: Tests (Highlight Popover)

    /// iOS 26.3 rebuilt the bottom accessory and closed a popover attached inside it
    func testHighlightPopoverStaysOpen() {
        launch()
        openLongChapter()
        selectVerse(3)

        app.buttons["Highlight"].tap()
        let yellow = app.buttons["Add Yellow Highlight"]
        XCTAssertTrue(yellow.waitForExistence(timeout: 5), "The highlight popover did not open")

        assertStaysOnScreen(yellow, for: 2, "The highlight popover closed by itself")
    }

    /// v1.0.1 drew the color buttons but they ignored taps
    func testPickingHighlightColorSavesHighlight() {
        launch()
        openLongChapter()
        selectVerse(5)

        app.buttons["Highlight"].tap()
        let green = app.buttons["Add Green Highlight"]
        XCTAssertTrue(green.waitForExistence(timeout: 5), "The highlight popover did not open")
        for label in Self.swatchLabels {
            XCTAssertTrue(app.buttons[label].isHittable, "\(label) can't be tapped")
        }

        green.tap()
        XCTAssertTrue(green.waitForNonExistence(timeout: 5), "Picking a color did not close the popover")

        // Saving deselects; select the verse again to read its highlight state
        if app.buttons["Deselect Verses"].waitForNonExistence(timeout: 3) {
            selectVerse(5)
        }
        XCTAssertTrue(app.buttons["Remove Highlight"].waitForExistence(timeout: 5),
                      "Genesis 2:5 was not highlighted")
    }

    /// v1.0.1 placed the popover a fixed distance from the trailing edge, away from the pen
    func testHighlightPopoverPointsAtPen() {
        launch()
        openLongChapter()
        selectVerse(3)

        assertHighlightPopoverPointsAtPen()
    }

    /// The pen moves as the accessory's text grows; the popover must follow it
    func testHighlightPopoverPointsAtPenAtLargestTextSize() {
        launch(arguments: ["-UIPreferredContentSizeCategoryName",
                           "UICTContentSizeCategoryAccessibilityXXXL"])
        openLongChapter()
        selectVerse(3)

        assertHighlightPopoverPointsAtPen()
    }

    /// A minimized tab bar moves the accessory (and its pen) next to the Read tab
    func testHighlightPopoverPointsAtPenWithMinimizedTabBar() {
        launch()
        openLongChapter()
        selectVerse(3)

        app.scrollViews.firstMatch.swipeUp()
        let savedTab = tabButton("Saved")
        let minimized = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == false"),
                                                  object: savedTab)
        XCTAssertEqual(XCTWaiter().wait(for: [minimized], timeout: 5), .completed,
                       "Scrolling the long chapter did not minimize the tab bar")

        assertHighlightPopoverPointsAtPen()
    }

    // MARK: Tests (Passage Picker)

    /// iOS 26.3 closed the picker sheet when the accessory was rebuilt, and crashed when the
    /// sheet zoomed back into the accessory on close
    func testPassagePickerStaysOpenAndCloses() {
        launch()
        openPassagePicker()

        let close = app.buttons["Close"]
        assertStaysOnScreen(close, for: 2, "The passage picker closed by itself")

        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "The passage picker did not close")
        XCTAssertEqual(app.state, .runningForeground, "Closing the passage picker crashed the app")
        XCTAssertTrue(app.buttons["Next Chapter"].waitForExistence(timeout: 5),
                      "The Reader is gone after closing the passage picker")
    }

    // MARK: Tests (Scrolling and Footnotes)

    /// ScrollViewReader replaced ScrollPosition; the Reader must still scroll to a selection
    /// opened from Saved (onAppear path: Genesis 2 is not loaded yet)
    func testReadPassageFromSavedScrollsToVerse() {
        launch()
        tabButton("Saved").tap()

        // The card's passage name is plain text; the card is a labeled button only in selection mode
        let row = app.staticTexts["Genesis 2:60"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Saved has no Genesis 2:60 highlight")
        row.press(forDuration: 1)

        let readPassage = app.buttons["Read Passage"]
        XCTAssertTrue(readPassage.waitForExistence(timeout: 5), "The Saved row's menu has no Read Passage")
        readPassage.tap()

        XCTAssertTrue(app.staticTexts["2:60"].waitForExistence(timeout: 10),
                      "Read Passage did not select Genesis 2:60")

        let verseSixty = fixtureLine(60)
        let scrolledToVerse = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"),
                                                        object: verseSixty)
        XCTAssertEqual(XCTWaiter().wait(for: [scrolledToVerse], timeout: 5), .completed,
                       "The Reader did not scroll to Genesis 2:60")
        XCTAssertFalse(fixtureLine(1).isHittable, "The Reader stayed at the top of the chapter")
    }

    /// Wrapping Saved cards in .equatable() silently turned off their swipe actions
    func testSwipingSavedCardOffersDelete() throws {
        guard #available(iOS 27.0, *) else {
            throw XCTSkip("Swipe actions outside a List need iOS 27")
        }
        launch()
        tabButton("Saved").tap()

        let row = app.staticTexts["Genesis 2:60"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Saved has no Genesis 2:60 highlight")
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -120, dy: 0)))

        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "Swiping the card showed no Delete button")
        // lets the card finish sliding before the tap
        assertStaysOnScreen(delete, for: 1, "The Delete button closed by itself")
        delete.tap()
        XCTAssertTrue(app.buttons["Delete Annotation"].waitForExistence(timeout: 5),
                      "Delete did not ask for confirmation")
    }

    /// Footnote tap areas read each paragraph's text layout from inside ReaderPassageParagraphText
    func testFootnoteMarkerOpensFootnote() {
        launch()
        openLongChapter()

        let marker = app.links.matching(NSPredicate(format: "label BEGINSWITH %@", "†")).firstMatch
        XCTAssertTrue(marker.waitForExistence(timeout: 5), "Genesis 2 shows no footnote marker")
        marker.tap()

        let footnote = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Fixture footnote for verse three"))
            .firstMatch
        XCTAssertTrue(footnote.waitForExistence(timeout: 5), "Tapping the footnote marker did not open the footnote")
    }

    // MARK: Tests (Performance)

    /// Guards the Micah 1 scroll lag (every paragraph rebuilt as the top paragraph changed)
    ///
    /// Reports scroll hitches; set a baseline in Xcode on a real device so a regression fails.
    func testScrollingLongChapterPerformance() {
        launch()
        openLongChapter()

        let passage = app.scrollViews.firstMatch
        let options = XCTMeasureOptions()
        options.invocationOptions = [.manuallyStop]

        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            passage.swipeUp(velocity: .fast)
            stopMeasuring()
            passage.swipeDown(velocity: .fast)
            passage.swipeDown(velocity: .fast)
        }
    }

    // MARK: Functions (Private)

    /// Launches into the fixture Reader (Genesis 1)
    private func launch(arguments: [String] = []) {
        app.launchArguments = ["-uiTestFixtures"] + arguments
        app.launch()

        XCTAssertTrue(app.buttons["Next Chapter"].waitForExistence(timeout: 15),
                      "The Reader did not finish loading the fixture passage")

        // Stop before any further real requests or library writes if the build ignored the argument
        let fixtureGenesisOne = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "of the first fixture chapter"))
            .firstMatch
        XCTAssertTrue(fixtureGenesisOne.waitForExistence(timeout: 5),
                      "The app is not in -uiTestFixtures mode (no fixture Genesis 1); it is using real data")
    }

    /// Moves from Genesis 1 to Genesis 2, the 64-paragraph fixture chapter
    private func openLongChapter() {
        app.buttons["Next Chapter"].tap()

        XCTAssertTrue(fixtureLine(1).waitForExistence(timeout: 10),
                      "Genesis 2 (the long fixture chapter) did not load")
    }

    /// The element showing one fixture line: its paragraph, or the verse link inside it
    ///
    /// "Line 1 of" can't match "Line 10 of", so each number finds only its own line
    private func fixtureLine(_ number: Int) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Line \(number) of the long fixture chapter"))
            .firstMatch
    }

    /// Taps a fixture line's text and waits for the accessory to show its verse
    private func selectVerse(_ number: Int, file: StaticString = #filePath, line: UInt = #line) {
        let fixture = fixtureLine(number)
        XCTAssertTrue(fixture.waitForExistence(timeout: 5),
                      "Line \(number) is not in the passage", file: file, line: line)

        revealInUpperHalf(fixture)

        // First text line, left of center: the paragraph spans the full width, but its text may not
        let firstLineOffset = min(20, fixture.frame.height / 2)
        fixture.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0))
            .withOffset(CGVector(dx: 0, dy: firstLineOffset))
            .tap()

        XCTAssertTrue(app.staticTexts["2:\(number)"].waitForExistence(timeout: 5),
                      "Tapping line \(number) did not select Genesis 2:\(number)", file: file, line: line)
    }

    /// Drags the passage until the element's first line sits in the upper half of the screen,
    /// clear of the tab bar and accessory (at large text sizes line 3 starts under them)
    private func revealInUpperHalf(_ element: XCUIElement) {
        let window = app.windows.firstMatch.frame
        let passage = app.scrollViews.firstMatch
        let targetY = window.minY + window.height * 0.35
        let maxDrag = window.height * 0.35

        for _ in 0..<5 {
            let firstLineY = element.frame.minY + 20
            if firstLineY > window.minY + 120 && firstLineY < window.midY {
                return
            }

            let drag = max(-maxDrag, min(maxDrag, firstLineY - targetY))
            let start = passage.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            // slow drag + hold: no fling, so the passage stops where the drag ends
            start.press(forDuration: 0.05,
                        thenDragTo: start.withOffset(CGVector(dx: 0, dy: -drag)),
                        withVelocity: .slow,
                        thenHoldForDuration: 0.3)
        }
    }

    /// Opens the highlight popover and checks it sits above the pen with the pen inside its width,
    /// centered on the pen unless the screen edge pushed it aside
    private func assertHighlightPopoverPointsAtPen(file: StaticString = #filePath, line: UInt = #line) {
        let pen = app.buttons["Highlight"]
        XCTAssertTrue(pen.waitForExistence(timeout: 5), "No Highlight button", file: file, line: line)
        let penFrame = pen.frame
        pen.tap()

        let swatches = Self.swatchLabels.map { app.buttons[$0] }
        XCTAssertTrue(swatches[0].waitForExistence(timeout: 5),
                      "The highlight popover did not open", file: file, line: line)
        // lets the presentation animation finish before reading frames
        assertStaysOnScreen(swatches[0], for: 1, "The highlight popover closed by itself", file: file, line: line)

        let popoverFrame = swatches.dropFirst().reduce(swatches[0].frame) { $0.union($1.frame) }
        let screenFrame = app.windows.firstMatch.frame

        XCTAssertLessThanOrEqual(popoverFrame.maxY, penFrame.minY,
                                 "The popover overlaps the pen", file: file, line: line)
        XCTAssertLessThan(penFrame.minY - popoverFrame.maxY, 80,
                          "The popover is too far above the pen", file: file, line: line)
        XCTAssertTrue(popoverFrame.minX <= penFrame.midX && penFrame.midX <= popoverFrame.maxX,
                      "The popover is not over the pen (popover \(popoverFrame), pen \(penFrame))",
                      file: file, line: line)

        let isPushedByScreenEdge = popoverFrame.minX - screenFrame.minX < 20
            || screenFrame.maxX - popoverFrame.maxX < 20
        if !isPushedByScreenEdge {
            XCTAssertEqual(popoverFrame.midX, penFrame.midX, accuracy: 24,
                           "The popover is not centered on the pen", file: file, line: line)
        }
    }

    /// Fails if the element disappears within the given time
    private func assertStaysOnScreen(_ element: XCUIElement,
                                     for seconds: TimeInterval,
                                     _ message: String,
                                     file: StaticString = #filePath,
                                     line: UInt = #line) {
        let disappeared = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                                    object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [disappeared], timeout: seconds), .timedOut,
                       message, file: file, line: line)
    }

    /// A tab bar button; iOS 26+ may not expose the tab bar as a tab bar
    private func tabButton(_ name: String) -> XCUIElement {
        let tabBarButton = app.tabBars.buttons[name]
        return tabBarButton.waitForExistence(timeout: 2) ? tabBarButton : app.buttons[name]
    }

    /// Opens the passage picker sheet; its button's label is the current passage, so tap
    /// the space between the chapter buttons instead of looking it up by label
    private func openPassagePicker() {
        let previousFrame = app.buttons["Previous Chapter"].frame
        let nextFrame = app.buttons["Next Chapter"].frame
        let center = CGVector(dx: (previousFrame.maxX + nextFrame.minX) / 2,
                              dy: (previousFrame.midY + nextFrame.midY) / 2)

        app.coordinate(withNormalizedOffset: .zero).withOffset(center).tap()

        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5),
                      "The passage picker did not open")
    }
}
