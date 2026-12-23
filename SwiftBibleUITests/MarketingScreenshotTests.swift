//
//  MarketingScreenshotTests.swift
//  SwiftBibleUITests
//

import XCTest

/// Captures the raw App Store screenshots into `Public/MarketingScreenshots/v<app version>/`
///
/// Run the `SwiftBibleScreenshots` scheme's tests on the "17 Pro 27.3" Simulator. Existing captures of
/// the same version are replaced. The scheme sets the 9:41 status bar and clears it afterwards.
///
/// Launches with `-marketingScreenshots`: seeded in-memory library and fixed Reader settings, so the
/// Simulator's own library and settings are never touched. Scripture comes from the app's passage
/// cache; only chapters missing from it are requested.
///
/// `testListenMode` plays audio, and downloads the Listen voices (137 MB) if the Simulator lacks them.
@MainActor
final class MarketingScreenshotTests: XCTestCase {

    // MARK: Properties (Private)

    private static let simulatorName = "17 Pro 27.3"

    /// Set by SwiftBibleScreenshots.xctestplan
    private static let directoryVariable = "MARKETING_SCREENSHOT_DIRECTORY"

    // AccentColor in Assets.xcassets, as red/green/blue 0...255 in sRGB
    private static let lightAccent = [115, 67, 39]
    private static let darkAccent = [160, 124, 102]

    private var app: XCUIApplication!
    private var outputDirectory: URL!
    private var originalAppearance: XCUIDevice.Appearance?

    // MARK: Setup

    override func setUp() async throws {
        continueAfterFailure = false

        let environment = ProcessInfo.processInfo.environment
        guard let path = environment[Self.directoryVariable] else {
            throw XCTSkip("Run these with the SwiftBibleScreenshots scheme")
        }
        XCTAssertEqual(environment["SIMULATOR_DEVICE_NAME"], Self.simulatorName,
                       "Screenshots must be captured on the \(Self.simulatorName) Simulator")

        outputDirectory = URL(filePath: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        originalAppearance = XCUIDevice.shared.appearance
        XCUIDevice.shared.appearance = .light
        app = XCUIApplication()
    }

    override func tearDown() async throws {
        app?.terminate()
        if let originalAppearance {
            XCUIDevice.shared.appearance = originalAppearance
        }
    }

    // MARK: Tests

    /// Framed as MarketScrn-1a and 1b: top of John 1
    func testReader() throws {
        launch()
        XCTAssertTrue(text("In the beginning was the Word").waitForExistence(timeout: 30),
                      "John 1 (NIV) did not load")

        try capture("01-reader-splash-john-1")
    }

    /// Framed as MarketScrn-2: John 3:16 selected with the highlight colors open
    func testHighlightPopover() throws {
        launch(chapter: 3)
        let verse = text("For God so loved the world")
        XCTAssertTrue(verse.waitForExistence(timeout: 30), "John 3 (NIV) did not load")

        // Past the verse first: scrolling back up is what brings the full tab bar back
        scroll(verse, toY: 180)
        // same position as the v1.1 capture
        scroll(verse, toY: 287.67)

        verse.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0))
            .withOffset(CGVector(dx: 0, dy: 12))
            .tap()
        XCTAssertTrue(app.staticTexts["3:16"].waitForExistence(timeout: 5), "John 3:16 was not selected")

        app.buttons["Highlight"].tap()
        XCTAssertTrue(app.buttons["Add Yellow Highlight"].waitForExistence(timeout: 5),
                      "The highlight popover did not open")

        try capture("02-verse-actions-highlight-popover")
    }

    /// Note and tags open for John 15:5, with the keyboard showing
    func testAnnotationEditor() throws {
        launch(chapter: 15)
        let verse = text("I am the vine; you are the branches")
        XCTAssertTrue(verse.waitForExistence(timeout: 30), "John 15 (NIV) did not load")

        verse.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0))
            .withOffset(CGVector(dx: 0, dy: 12))
            .tap()
        XCTAssertTrue(app.staticTexts["15:5"].waitForExistence(timeout: 5), "John 15:5 was not selected")

        app.buttons["Notes and Tags"].tap()
        // The keyboard element exists even while hidden, so check a key
        let keyboardIsVisible = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"),
                                                          object: app.keys["q"])
        XCTAssertEqual(XCTWaiter().wait(for: [keyboardIsVisible], timeout: 10), .completed,
                       "The keyboard is hidden; turn off the Simulator's hardware keyboard setting")

        // The caret blinks; capture while it is hidden
        let note = app.textFields.firstMatch
        XCTAssertTrue(note.exists, "The editor has no note field")
        try capture("03-annotation-editor-keyboard") {
            !Self.contains(Self.lightAccent, $0, in: note.frame)
        }
    }

    /// Framed as MarketScrn-5: top of Saved
    func testSavedLibrary() throws {
        launch()
        app.buttons["Saved"].tap()

        // One phrase from each visible card's passage
        for phrase in ["is my shepherd", "neither death nor", "with all your heart", "renew their strength"] {
            XCTAssertTrue(text(phrase).waitForExistence(timeout: 30), "Saved has no passage with \"\(phrase)\"")
        }

        try capture("04-saved-library")
    }

    func testLinenTheme() throws {
        launchTheme("linen")
        collapseTabBar()
        try capture("05a-theme-linen")
    }

    func testInkTheme() throws {
        XCUIDevice.shared.appearance = .dark
        launchTheme("ink")
        collapseTabBar()
        try capture("05b-theme-ink")
    }

    func testFolioTheme() throws {
        launchTheme("folio")
        try capture("05c-theme-folio")
    }

    func testEmberTheme() throws {
        XCUIDevice.shared.appearance = .dark
        launchTheme("ember")
        try capture("05d-theme-ember")
    }

    /// Genesis 1 playing
    func testListenMode() throws {
        try captureListenMode("06-listen-mode")
    }

    /// Search results image, front phone: John 1 with 3 highlight colors and a note marker
    func testSearchSplashReader() throws {
        launch(theme: "paper")
        XCTAssertTrue(text("In the beginning was the Word").waitForExistence(timeout: 30),
                      "John 1 (NIV) did not load")

        try capture("07a-search-splash-reader")
    }

    /// Search results image, back phone: Listen Mode in dark mode
    func testSearchSplashListen() throws {
        XCUIDevice.shared.appearance = .dark
        try captureListenMode("07b-search-splash-listen", theme: "paper", accent: Self.darkAccent)
    }

    // MARK: Functions (Private)

    /// Captures Genesis 1 playing, with verse 3 being read
    private func captureListenMode(_ name: String,
                                   theme: String = "classic",
                                   accent: [Int] = MarketingScreenshotTests.lightAccent) throws {
        launch(book: "GEN", theme: theme)
        let verse = text("Let there be light")
        XCTAssertTrue(verse.waitForExistence(timeout: 30), "Genesis 1 (NIV) did not load")

        app.buttons["Listen"].tap()
        let play = app.buttons["Play"]
        XCTAssertTrue(play.waitForExistence(timeout: 5), "The Listen controls did not open")
        play.tap()
        // Long: the first run in a Simulator downloads the voices
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 480), "Listen did not start playing")

        // The verse being read has an accent-colored outline
        let frame = verse.frame
        _ = try screenshot(timeout: 60) { Self.contains(accent, $0, in: frame) }

        // Verse 2's outline needs a moment to fade out; verse 3 takes about 4 seconds to read
        try capture(name, settleTime: 1)
    }

    private func launch(book: String = "JHN", chapter: Int = 1, theme: String = "classic") {
        app.launchArguments = ["-marketingScreenshots",
                               "-marketingScreenshotBook", book,
                               "-marketingScreenshotChapter", "\(chapter)",
                               "-marketingScreenshotTheme", theme,
                               // system text size: Extra Large
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXL"]
        app.launch()
        XCTAssertTrue(app.buttons["Next Chapter"].waitForExistence(timeout: 30), "The Reader did not load")
    }

    /// Launches at the top of John 20
    private func launchTheme(_ theme: String) {
        launch(chapter: 20, theme: theme)
        XCTAssertTrue(text("Early on the first day").waitForExistence(timeout: 30), "John 20 (NIV) did not load")
    }

    /// Leaves the Reader 9 pt from the top with the tab bar collapsed
    ///
    /// The tab bar collapses after scrolling down 30 pt, and expands again after scrolling up 30 pt
    /// or within 8 pt of the top; hence down 38 pt, then up in two short scrolls
    private func collapseTabBar() {
        let passage = text("Early on the first day")
        let top = passage.frame.minY
        for offset in [38.0, 23.0, 9.0] {
            scroll(passage, toY: top - offset)
        }
        XCTAssertFalse(app.buttons["Saved"].isHittable, "The tab bar did not stay collapsed")
    }

    /// First element whose label contains the phrase
    private func text(_ phrase: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", phrase))
            .firstMatch
    }

    /// Drags the passage until the element's top is at `targetY` (within half a pixel)
    private func scroll(_ element: XCUIElement, toY targetY: CGFloat) {
        // A drag moves the passage slightly less than the finger; learned from each drag
        var lostDistance: CGFloat = 10

        for _ in 0..<12 {
            let startY = element.frame.minY
            let distance = targetY - startY
            if abs(distance) < 0.17 {
                return
            }

            // Limited so one drag stays on screen
            let wanted = max(-300, min(300, distance))
            let drag = wanted + (wanted > 0 ? lostDistance : -lostDistance)
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            // slow drag + hold: no fling, so the passage stops where the drag ends
            start.press(forDuration: 0.05,
                        thenDragTo: start.withOffset(CGVector(dx: 0, dy: drag)),
                        withVelocity: .slow,
                        thenHoldForDuration: 0.3)

            let moved = element.frame.minY - startY
            lostDistance += abs(wanted) - abs(moved)
        }

        XCTFail("Could not scroll the passage to \(targetY) (now at \(element.frame.minY))")
    }

    /// Waits for animations to finish, then writes `<name>.png` and attaches it to the test report
    private func capture(_ name: String,
                         settleTime: TimeInterval = 2,
                         when isAcceptable: (XCUIScreenshot) -> Bool = { _ in true }) throws {
        Thread.sleep(forTimeInterval: settleTime)
        let screenshot = try screenshot(timeout: 10, when: isAcceptable)

        try screenshot.pngRepresentation.write(to: outputDirectory.appending(path: "\(name).png"))

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Takes screenshots until one passes the check
    private func screenshot(timeout: TimeInterval,
                            when isAcceptable: (XCUIScreenshot) -> Bool) throws -> XCUIScreenshot {
        let deadline = Date.now.addingTimeInterval(timeout)
        repeat {
            let screenshot = XCUIScreen.main.screenshot()
            if isAcceptable(screenshot) {
                return screenshot
            }
        } while Date.now < deadline

        throw ScreenshotError.neverReachedExpectedState
    }

    private enum ScreenshotError: Error {
        case neverReachedExpectedState
    }

    /// Does this part of the screen (in points) contain this accent color?
    ///
    /// Finds things accessibility can't see: the note's caret and the Listen verse outline
    private static func contains(_ accent: [Int], _ screenshot: XCUIScreenshot, in frame: CGRect) -> Bool {
        let image = screenshot.image
        let area = frame.applying(CGAffineTransform(scaleX: image.scale, y: image.scale)).integral
        guard let cropped = image.cgImage?.cropping(to: area) else { return false }

        // Draw into a known layout: 4 bytes per pixel, sRGB
        var pixels = [UInt8](repeating: 0, count: cropped.width * cropped.height * 4)
        let context = CGContext(data: &pixels,
                                width: cropped.width,
                                height: cropped.height,
                                bitsPerComponent: 8,
                                bytesPerRow: cropped.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        context?.draw(cropped, in: CGRect(x: 0, y: 0, width: cropped.width, height: cropped.height))

        let matches = stride(from: 0, to: pixels.count, by: 4).count { index in
            (0..<3).allSatisfy { abs(Int(pixels[index + $0]) - accent[$0]) <= 12 }
        }
        return matches >= 20
    }
}
