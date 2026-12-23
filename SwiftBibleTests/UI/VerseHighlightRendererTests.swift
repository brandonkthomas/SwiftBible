//
//  VerseHighlightRendererTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-22.
//

import SwiftUI
import Testing
@testable import SwiftBible

@MainActor
struct VerseHighlightRendererTests {

    // MARK: Bridging Line Gaps

    /// A middle line grows up and down to the midpoints of the gaps around it;
    /// x and width still come from the segment
    @Test func middleLineGrowsHalfwayIntoEachGap() {
        let lineAbove = CGRect(x: 0, y: 0, width: 300, height: 20)   // 0...20
        let line = CGRect(x: 0, y: 32, width: 300, height: 20)       // 32...52
        let lineBelow = CGRect(x: 0, y: 64, width: 300, height: 20)  // 64...84
        let segment = CGRect(x: 40, y: 32, width: 200, height: 20)

        let bridged = VerseHighlightRenderer.bridgedRect(segment,
                                                         line: line,
                                                         lineAbove: lineAbove,
                                                         lineBelow: lineBelow)

        // top: (20 + 32) / 2 = 26, bottom: (52 + 64) / 2 = 58
        #expect(bridged == CGRect(x: 40, y: 26, width: 200, height: 32))
    }

    /// With no neighbor on a side, that edge stays on the line's own edge
    @Test func firstAndLastLinesKeepTheirOuterEdge() {
        let lineAbove = CGRect(x: 0, y: 0, width: 300, height: 20)
        let line = CGRect(x: 0, y: 32, width: 300, height: 20)
        let lineBelow = CGRect(x: 0, y: 64, width: 300, height: 20)
        let segment = CGRect(x: 40, y: 32, width: 200, height: 20)

        let first = VerseHighlightRenderer.bridgedRect(segment,
                                                       line: line,
                                                       lineAbove: nil,
                                                       lineBelow: lineBelow)
        let last = VerseHighlightRenderer.bridgedRect(segment,
                                                      line: line,
                                                      lineAbove: lineAbove,
                                                      lineBelow: nil)

        // first: top stays 32, bottom 58
        #expect(first == CGRect(x: 40, y: 32, width: 200, height: 26))
        // last: top 26, bottom stays 52
        #expect(last == CGRect(x: 40, y: 26, width: 200, height: 26))
    }

    /// Two neighboring segments meet on exactly the same y, even when the segment rects
    /// are shorter than their lines, so a later union leaves no hairline gap
    @Test func neighboringSegmentsMeetExactly() {
        let line1 = CGRect(x: 0, y: 0, width: 300, height: 20)    // 0...20
        let line2 = CGRect(x: 0, y: 33, width: 300, height: 20)   // 33...53
        let segment1 = CGRect(x: 120, y: 2, width: 180, height: 16)
        let segment2 = CGRect(x: 0, y: 34, width: 300, height: 18)

        let top = VerseHighlightRenderer.bridgedRect(segment1,
                                                     line: line1,
                                                     lineAbove: nil,
                                                     lineBelow: line2)
        let bottom = VerseHighlightRenderer.bridgedRect(segment2,
                                                        line: line2,
                                                        lineAbove: line1,
                                                        lineBelow: nil)

        // shared edge: (20 + 33) / 2 = 26.5
        #expect(top == CGRect(x: 120, y: 0, width: 180, height: 26.5))
        #expect(bottom == CGRect(x: 0, y: 26.5, width: 300, height: 26.5))
        #expect(top.maxY == bottom.minY)
    }

    // MARK: Merging Rects Into One Path

    /// Two bridged rects that share an edge merge into one outline; the area beside the
    /// shorter top rect stays outside, and outer corners stay rounded
    @Test func touchingRectsBecomeOneShape() {
        let top = CGRect(x: 120, y: 0, width: 180, height: 26.5)      // 0...26.5
        let bottom = CGRect(x: 0, y: 26.5, width: 300, height: 26.5)  // 26.5...53

        let path = VerseHighlightRenderer.selectionPath(for: [top, bottom], cornerRadius: 4)

        #expect(subpathCount(path) == 1)
        #expect(path.contains(CGPoint(x: 200, y: 26.5)))   // on the shared edge
        #expect(path.contains(CGPoint(x: 60, y: 40)))      // inside bottom only
        #expect(!path.contains(CGPoint(x: 60, y: 10)))     // left of top, above bottom
        #expect(!path.contains(CGPoint(x: 0.5, y: 27)))    // cut off by bottom's rounded top-left corner
    }

    /// Rects with space between them stay 2 separate outlines
    @Test func separatedRectsStayTwoShapes() {
        let top = CGRect(x: 120, y: 0, width: 180, height: 20)     // 0...20
        let bottom = CGRect(x: 0, y: 30, width: 300, height: 20)   // 30...50

        let path = VerseHighlightRenderer.selectionPath(for: [top, bottom], cornerRadius: 4)

        #expect(subpathCount(path) == 2)
        #expect(!path.contains(CGPoint(x: 200, y: 25)))    // in the 20...30 gap
    }

    /// No rects (no selected verse on this paragraph) gives an empty path
    @Test func noRectsGiveEmptyPath() {
        let path = VerseHighlightRenderer.selectionPath(for: [], cornerRadius: 4)

        #expect(path.isEmpty)
    }

    // MARK: Corner Points

    /// Touching rects become 1 clockwise loop; the shared right edge has no extra points,
    /// and rect order doesn't matter
    @Test func touchingRectsGiveOneCornerLoop() {
        let top = CGRect(x: 120, y: 0, width: 180, height: 26.5)      // x 120...300
        let bottom = CGRect(x: 0, y: 26.5, width: 300, height: 26.5)  // x 0...300

        let expected = [[CGPoint(x: 300, y: 0),
                         CGPoint(x: 300, y: 53),
                         CGPoint(x: 0, y: 53),
                         CGPoint(x: 0, y: 26.5),
                         CGPoint(x: 120, y: 26.5),
                         CGPoint(x: 120, y: 0)]]

        #expect(VerseHighlightRenderer.selectionCorners(for: [top, bottom]) == expected)
        #expect(VerseHighlightRenderer.selectionCorners(for: [bottom, top]) == expected)
    }

    /// Separate loops when rects don't touch, or touch but share no x range
    @Test func cornerLoopsStaySeparateWithoutSharedEdge() {
        let separated = [CGRect(x: 120, y: 0, width: 180, height: 20),   // 0...20
                         CGRect(x: 0, y: 30, width: 300, height: 20)]    // 30...50
        let sideBySide = [CGRect(x: 200, y: 0, width: 100, height: 26.5),   // x 200...300
                          CGRect(x: 0, y: 26.5, width: 150, height: 26.5)]  // x 0...150

        #expect(VerseHighlightRenderer.selectionCorners(for: separated).count == 2)
        #expect(VerseHighlightRenderer.selectionCorners(for: sideBySide).count == 2)
    }

    /// selectionPath fills the notch at top's bottom-left corner (120, 26.5),
    /// where it meets bottom's flat top edge
    @Test func selectionPathFillsCornerNotch() {
        let top = CGRect(x: 120, y: 0, width: 180, height: 26.5)
        let bottom = CGRect(x: 0, y: 26.5, width: 300, height: 26.5)

        let path = VerseHighlightRenderer.selectionPath(for: [top, bottom], cornerRadius: 4)

        #expect(path.contains(CGPoint(x: 120.3, y: 26.2)))
    }

    // MARK: Bridging Only Toward Selected Lines

    /// Three lines (0...20, 32...52, 64...84) shared by the tests below
    private let lines = [CGRect(x: 0, y: 0, width: 300, height: 20),
                         CGRect(x: 0, y: 32, width: 300, height: 20),
                         CGRect(x: 0, y: 64, width: 300, height: 20)]

    /// Each selected line bridges toward selected neighbors only; the outer edges of the
    /// first and last selected line stay on their own line's edge
    @Test func selectedLinesBridgeTowardEachOther() {
        let selections: [CGRect?] = [CGRect(x: 120, y: 0, width: 180, height: 20),
                                     CGRect(x: 0, y: 32, width: 300, height: 20),
                                     CGRect(x: 0, y: 64, width: 150, height: 20)]

        let bridged = VerseHighlightRenderer.bridgedRects(lines: lines, selections: selections)

        // gap midpoints: (20 + 32) / 2 = 26, (52 + 64) / 2 = 58
        #expect(bridged == [CGRect(x: 120, y: 0, width: 180, height: 26),   // 0...26
                            CGRect(x: 0, y: 26, width: 300, height: 32),    // 26...58
                            CGRect(x: 0, y: 58, width: 150, height: 26)])   // 58...84
    }

    /// A selected line with unselected neighbors doesn't grow into their gaps
    @Test func unselectedNeighborsAreNotBridged() {
        let selections: [CGRect?] = [nil, CGRect(x: 40, y: 32, width: 200, height: 20), nil]

        let bridged = VerseHighlightRenderer.bridgedRects(lines: lines, selections: selections)

        #expect(bridged == [CGRect(x: 40, y: 32, width: 200, height: 20)])
    }

    /// No selected lines gives no rects
    @Test func noSelectedLinesGiveNoRects() {
        let bridged = VerseHighlightRenderer.bridgedRects(lines: lines, selections: [nil, nil, nil])

        #expect(bridged.isEmpty)
    }

    // MARK: Revealing Next to a Settled Selection

    /// The circle reaches the farthest corner of what changed (plus the 4 pt corner radius),
    /// and ignores settled lines that stay the same
    @Test func revealRadiusCoversOnlyChangedRects() {
        let unchanged = CGRect(x: 0, y: 0, width: 300, height: 26)
        let settledLine = CGRect(x: 0, y: 26, width: 100, height: 26)
        let joinedLine = CGRect(x: 0, y: 26, width: 200, height: 26)

        let radius = VerseHighlightRenderer.revealRadius(from: CGPoint(x: 200, y: 39),
                                                         selected: [unchanged, joinedLine],
                                                         settled: [unchanged, settledLine],
                                                         cornerRadius: 4)

        // dx: 200 - 0 = 200, dy: 13 + 4 = 17
        #expect(radius == hypot(200, 17))
    }

    /// Verse 2 fully revealed next to settled verse 1 looks the same as both verses settled,
    /// so selecting verse 3 next doesn't change how 1 and 2 are drawn
    ///
    /// 0.9999 = last moment of the animation, when both outlines are still drawn + clipped
    @Test(arguments: [CGFloat(120), 200, 400], [CGFloat(0.9999), 1])
    func finishedRevealMatchesSettledSelection(width: CGFloat, progress: CGFloat) throws {
        let revealed = try pixels(settled: 1...1, revealing: 2...2, width: width, progress: progress)
        let settled = try pixels(settled: 1...2, revealing: nil, width: width)
        try #require(revealed.count == settled.count)

        // tolerance: edges drawn twice (settled over revealed) antialias slightly darker
        let biggestDifference = zip(revealed, settled).map { abs(Int($0) - Int($1)) }.max() ?? 0
        #expect(biggestDifference <= 40)
    }

    // MARK: Selection Outline

    /// The outline covers a band inside the edge only: not the middle, not outside,
    /// and not the edge shared by 2 joined lines
    @Test func outlineStaysInsideEdge() {
        let top = CGRect(x: 120, y: 0, width: 180, height: 30)
        let bottom = CGRect(x: 0, y: 30, width: 300, height: 30)

        let outline = VerseHighlightRenderer.selectionOutline(for: [top, bottom],
                                                              cornerRadius: 4,
                                                              width: 1.5)
        func isDrawn(_ x: CGFloat, _ y: CGFloat) -> Bool {
            outline.contains(CGPoint(x: x, y: y), eoFill: true)
        }

        #expect(isDrawn(200, 1))      // just inside top's top edge
        #expect(isDrawn(299, 30))     // just inside the right edge, where the lines meet
        #expect(isDrawn(60, 31))      // just inside bottom's top edge, left of top
        #expect(isDrawn(121, 15))     // just inside top's left edge
        #expect(!isDrawn(200, -1))    // outside
        #expect(!isDrawn(119, 15))    // outside, left of top
        #expect(!isDrawn(200, 3))     // past the outline's width
        #expect(!isDrawn(200, 30))    // shared edge
    }

    // MARK: Animated Selection Outline

    /// With a running time the outline changes as time passes; the fill and
    /// everything outside the selection stay the same
    @Test func selectionTimeAnimatesOutlineOnly() throws {
        let empty = try pixels(settled: nil, revealing: nil, width: 200)
        let still = try pixels(settled: 1...2, revealing: nil, width: 200)
        let early = try pixels(settled: 1...2, revealing: nil, width: 200, selectionTime: 1)
        let later = try pixels(settled: 1...2, revealing: nil, width: 200, selectionTime: 3)

        #expect(early != still)
        #expect(early != later)

        let outside = still.indices.filter { still[$0] == empty[$0] }
        #expect(outside.allSatisfy { early[$0] == empty[$0] })

        // the outline is thin, so most selected pixels are fill and never change
        let selected = still.indices.filter { still[$0] != empty[$0] }
        let changed = selected.filter { early[$0] != later[$0] }
        #expect(changed.count < selected.count / 2)
    }

    // MARK: Hand-Drawn Highlights

    /// 3 pt on both sides, except when something follows on the same line
    @Test func paddingStopsBeforeFollowingRun() {
        let segment = CGRect(x: 40, y: 10, width: 200, height: 20)

        #expect(VerseHighlightRenderer.paddedRect(segment, isFollowedByRun: false)
                == CGRect(x: 37, y: 10, width: 206, height: 20))
        #expect(VerseHighlightRenderer.paddedRect(segment, isFollowedByRun: true)
                == CGRect(x: 37, y: 10, width: 203, height: 20))
    }

    /// Highlights never move, even while a selection elsewhere in the paragraph is pulsing
    @Test func highlightsAreStatic() throws {
        let plain = try pixels(settled: nil, revealing: nil, width: 200)
        let early = try pixels(settled: nil, revealing: nil, width: 200, selectionTime: 1, highlights: [1: .yellow])
        let later = try pixels(settled: nil, revealing: nil, width: 200, selectionTime: 3, highlights: [1: .yellow])

        #expect(early != plain)
        #expect(early == later)
    }

    /// No part of a highlight's stroke shows around the selection covering it
    @Test(arguments: [CGFloat(120), 200, 400])
    func selectionCoversHighlight(width: CGFloat) throws {
        let selected = try pixels(settled: 1...2, revealing: nil, width: width)
        let both = try pixels(settled: 1...2, revealing: nil, width: width, highlights: [1: .pink, 2: .blue])
        try #require(selected.count == both.count)

        let biggestDifference = zip(selected, both).map { abs(Int($0) - Int($1)) }.max() ?? 0
        #expect(biggestDifference <= 40)
    }

    // MARK: Helpers

    /// Draw 3 short verses with number labels between them; returns raw RGBA bytes
    private func pixels(settled: ClosedRange<Int>?,
                        revealing: ClosedRange<Int>?,
                        width: CGFloat,
                        progress: CGFloat = 1,
                        selectionTime: Float? = nil,
                        highlights: [Int: VerseAnnotationHighlightColor] = [:]) throws -> [UInt8] {
        func verse(_ number: Int, _ body: String) -> Text {
            let label = Text(verbatim: "\(number) ").customAttribute(VerseLabelAttribute(number: number))
            let text = Text(verbatim: body).customAttribute(VerseNumberAttribute(number: number))
            return Text("\(label)\(text)")
        }

        let passage = Text("\(verse(1, "In the beginning was the Word. "))\(verse(2, "The same was. "))\(verse(3, "All things were made."))")
            .foregroundStyle(.clear) // compare fills only
            .lineSpacing(10)
            .textRenderer(VerseHighlightRenderer(settledVerses: settled,
                                                 revealingVerses: revealing,
                                                 fadingVerses: nil,
                                                 tapOrigin: nil,
                                                 progress: progress,
                                                 fadeProgress: 0,
                                                 selectionTime: selectionTime,
                                                 bookmarkColor: .white,
                                                 persistedHighlights: highlights))
            .frame(width: width, alignment: .leading)
            .background(.white)

        let renderer = ImageRenderer(content: passage)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)

        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(data: &bytes,
                                             width: image.width,
                                             height: image.height,
                                             bitsPerComponent: 8,
                                             bytesPerRow: image.width * 4,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return bytes
    }

    /// Each separate outline in a Path starts with a move; count them
    private func subpathCount(_ path: Path) -> Int {
        var count = 0
        path.forEach { element in
            if case .move = element { count += 1 }
        }
        return count
    }
}
