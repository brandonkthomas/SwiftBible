//
//  VerseHighlightRenderer.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 7/6/26.
//

import SwiftUI

@Animatable
struct VerseHighlightRenderer: TextRenderer {

    // MARK: Properties

    /// Which verses have already been highlighted + can skip re-animation?
    @AnimatableIgnored // can't interpolate Animatable; ignore
    let settledVerses: ClosedRange<Int>?

    /// Which verses do we need to highlight?
    @AnimatableIgnored // can't interpolate Animatable; ignore
    let revealingVerses: ClosedRange<Int>?

    /// Which verses do we need to fade out?
    @AnimatableIgnored
    let fadingVerses: ClosedRange<Int>?

    /// Which verses have notes/tags? (We need to draw an icon on their verse labels)
    @AnimatableIgnored // this is not animated
    var annotatedVerses: Set<Int> = []

    /// Which verses are being read aloud by Listen module right now (if any)?
    @AnimatableIgnored
    var activelySpeakingVerses: ClosedRange<Int>?

    /// Which verses were read aloud just before the current ones? (outline fades out)
    @AnimatableIgnored
    var fadingSpeakingVerses: ClosedRange<Int>? = nil

    /// Where on the screen was this tap positioned?
    @AnimatableIgnored // this is not animated
    let tapOrigin: CGPoint?

    // CGFloat is basic type for floating-point scalars in Core Graphics
    var progress: CGFloat

    /// Progress for fading-out highlights on deselection
    var fadeProgress: CGFloat

    /// Cross-fade progress between fadingSpeakingVerses (out) and activelySpeakingVerses (in)
    var speakingProgress: CGFloat = 1

    /// Seconds for the selection shader (see VerseSelectionTimeline); nil = outline holds still
    @AnimatableIgnored
    var selectionTime: Float? = nil

    /// What's our current configured theme?
    @AnimatableIgnored
    var bookmarkColor: Color

    /// Keep track of all highlighted verse ranges + their colors (according to LibraryRepository)
    @AnimatableIgnored
    let persistedHighlights: [Int: VerseAnnotationHighlightColor]

    /// Optional: used for views outside of main ReaderPassageView
    @AnimatableIgnored // this is not animated
    var opacity: CGFloat = 1

    // MARK: Functions (Implementations)

    /// Custom text drawing behavior for highlights
    ///
    /// Implementation of TextRenderer
    func draw(layout: Text.Layout,
              in ctx: inout GraphicsContext) {
        // Outline around the verses being read aloud, unioned across every segment
        // so touching segments merge into one shape instead of overlapping strokes
        var speakingOutline = Path()
        var fadingSpeakingOutline = Path()

        // per-line selection rects (1 slot per line; nil = line has no verse in that state)
        // index-aligned w/ lineRects so bridgedRects can check neighbors
        var lineRects: [CGRect] = []
        var selectedRects: [CGRect?] = [] // settled + revealing
        var settledRects: [CGRect?] = []
        var fadingRects: [CGRect?] = []

        // very first revealing segment (nil = nothing to reveal); fallback origin for the tap animation
        var firstRevealingRect: CGRect?

        // Text.Layout is a collection of lines
        // each line is a collection of runs
        // 1. Backgrounds for ALL lines first, so the outline + glyphs always sit above every fill
        for line in layout {
            lineRects.append(line.typographicBounds.rect)
            var selectedRect: CGRect?
            var settledRect: CGRect?
            var fadingRect: CGRect?

            // One rounded rect per verse segment on this line
            for segment in segments(in: line) {
                let number = segment.number
                let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .path(in: segment.rect)

                if activelySpeakingVerses?.contains(number) == true {
                    speakingOutline = speakingOutline.union(shape)
                }
                if fadingSpeakingVerses?.contains(number) == true {
                    fadingSpeakingOutline = fadingSpeakingOutline.union(shape)
                }

                // persisted layer as base so that selections still draw over top
                if let highlightColor = persistedHighlights[number] {
                    ctx.fill(shape, with: .color(highlightColor.uiColor.opacity(opacity)))
                }

                // Collect selection segments; merged into one rect per line per state
                let isRevealing = revealingVerses?.contains(number) == true
                let isSettled = settledVerses?.contains(number) == true
                if isRevealing, firstRevealingRect == nil {
                    firstRevealingRect = segment.rect
                }
                if isRevealing || isSettled {
                    selectedRect = selectedRect?.union(segment.rect) ?? segment.rect
                }
                if isSettled {
                    settledRect = settledRect?.union(segment.rect) ?? segment.rect
                }
                if fadingVerses?.contains(number) == true {
                    fadingRect = fadingRect?.union(segment.rect) ?? segment.rect
                }
            }

            selectedRects.append(selectedRect)
            settledRects.append(settledRect)
            fadingRects.append(fadingRect)
        }

        // Selection fills: one joined path per state, drawn above persisted highlights
        let selectionCornerRadius: CGFloat = 4

        let bridgedSettledRects = Self.bridgedRects(lines: lineRects, selections: settledRects)

        // TAP ANIMATION
        // Fill the WHOLE selection (settled + revealing) as one path, clipped to a growing circle,
        // so new verses are already joined to settled ones (incl. the verse number between them)
        var reveal: (path: Path, circle: Path)?
        if let firstRevealingRect {
            let bridgedSelectedRects = Self.bridgedRects(lines: lineRects, selections: selectedRects)

            // our provided tapOrigin OR the very first revealing rect (fallback)
            let origin = tapOrigin ?? CGPoint(x: firstRevealingRect.minX, y: firstRevealingRect.midY)
            let maxRadius = Self.revealRadius(from: origin,
                                              selected: bridgedSelectedRects,
                                              settled: bridgedSettledRects,
                                              cornerRadius: selectionCornerRadius)

            // FIX: iOS 26.x drops ellipse-in animation when radius < 1
            let r: CGFloat = max(progress * maxRadius, 1)
            let circlePath = Path(ellipseIn: CGRect(x: origin.x - r,
                                                    y: origin.y - r,
                                                    width: 2*r,
                                                    height: 2*r))

            let selectedPath = Self.selectionPath(for: bridgedSelectedRects,
                                                  cornerRadius: selectionCornerRadius)

            var masked = ctx
            masked.clip(to: circlePath)
            masked.fill(selectedPath,
                        with: .color(.readerVerseSelection))

            reveal = (path: selectedPath, circle: circlePath)
        }

        // Settled verses stay filled (no clip)
        let settledPath = Self.selectionPath(for: bridgedSettledRects,
                                             cornerRadius: selectionCornerRadius)
        if !settledPath.isEmpty {
            ctx.fill(settledPath,
                     with: .color(.readerVerseSelection))
        }

        // Selection outline, above both fills
        // - inside the circle: outline of the whole joined selection
        // - outside the circle: outline of the settled verses only
        // so the old edge between settled + new verses disappears as the circle passes over it
        if let reveal {
            var insideCircle = ctx
            insideCircle.clip(to: reveal.circle)
            strokeSelectionOutline(reveal.path, in: insideCircle)
        }
        if !settledPath.isEmpty {
            var outsideCircle = ctx
            if let reveal {
                outsideCircle.clip(to: reveal.circle, options: .inverse)
            }
            strokeSelectionOutline(settledPath, in: outsideCircle)
        }

        let fadingPath = Self.selectionPath(
            for: Self.bridgedRects(lines: lineRects, selections: fadingRects),
            cornerRadius: selectionCornerRadius)
        if !fadingPath.isEmpty {
            var faded = ctx
            faded.opacity *= fadeProgress
            faded.fill(fadingPath,
                       with: .color(.readerVerseSelection))
            strokeSelectionOutline(fadingPath, in: faded)
        }

        // 2. Listen Mode outline
        // - Above fills (not hidden by highlights)
        // - below glyphs (never crosses text)
        // - zero-length dashes & round caps render as dots
        // - cross-fade: previous verses fade out while current verses fade in
        let speakingStyle = StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0, 4])
        if !fadingSpeakingOutline.isEmpty {
            ctx.stroke(fadingSpeakingOutline,
                       with: .color(.accentColor.opacity(opacity * (1 - speakingProgress))),
                       style: speakingStyle)
        }
        if !speakingOutline.isEmpty {
            ctx.stroke(speakingOutline,
                       with: .color(.accentColor.opacity(opacity * speakingProgress)),
                       style: speakingStyle)
        }

        // 3. Glyphs drawn after all backgrounds so no fill covers text
        for line in layout {
            for run in line {
                // Does this run carry our custom annotation label attribute?
                if let annotatedNumber = run[VerseLabelAttribute.self]?.number,
                   annotatedVerses.contains(annotatedNumber) {
                    let bookmarkRect = cgRect(for: run, in: line)
                    ctx.fill(bookmarkPath(in: bookmarkRect), with: .color(.readerVerseLabelBookmarkIndicator))

                    // Recolor the number to the page color for contrast against the bookmark:
                    // draw the glyphs into their own layer, then paint with .sourceIn, which only
                    // keeps paint where glyph pixels already exist (anti-aliasing preserved)
                    // The outer layer isolates the blend so it can't affect anything drawn earlier
                    ctx.drawLayer { layer in
                        // Inner layer so the filter applies to the glyphs ONLY (not the fill below)
                        // Labels use .secondary, which is partly transparent (~60%); .sourceIn
                        // keeps that transparency, so scale glyph alpha up to fully opaque first
                        layer.drawLayer { glyphs in
                            var opaqueGlyphs = ColorMatrix()
                            opaqueGlyphs.a4 = 3
                            glyphs.addFilter(.colorMatrix(opaqueGlyphs))
                            glyphs.draw(run)
                        }

                        // Finite rect covering the number (superscript sits inside the bookmark);
                        // padded so no glyph edge falls outside the paint
                        let paintRect = bookmarkRect
                            .union(run.typographicBounds.rect)
                            .insetBy(dx: -4, dy: -4)
                        layer.blendMode = .sourceIn
                        layer.fill(Path(paintRect), with: .color(bookmarkColor))
                    }
                    continue
                }

                ctx.draw(run)
            }
        }
    }

    // MARK: Functions (Static)

    /// Return a bridged rect that stretches 1 segment halfway into the gaps above/below its line
    static func bridgedRect(_ segment: CGRect,
                            line: CGRect,
                            lineAbove: CGRect?,
                            lineBelow: CGRect?) -> CGRect {
        // top and bottom only come from line rects
        // when there is a line above, look at bottom of line above and top of this line
        // when a neighbor is nil, that edge stays on line's own edge
        let topEdgeY: CGFloat
        if let lineAbove {
            // maxY is lowest point of line above; minY is highest point of current line
            topEdgeY = (lineAbove.maxY + line.minY) / 2 // avg
        } else {
            // this is the topmost line
            topEdgeY = line.minY
        }

        let bottomEdgeY: CGFloat
        if let lineBelow {
            bottomEdgeY = (lineBelow.minY + line.maxY) / 2 // avg
        } else {
            // this is the bottom-most line
            bottomEdgeY = line.maxY
        }

        // distance from top to bottom
        var height: CGFloat {
            bottomEdgeY - topEdgeY
        }

        // x and width only come from segment
        return CGRect(x: segment.minX, // left edge
                      y: topEdgeY,
                      width: segment.width,
                      height: height)
    }

    /// create joined Path for a given set of rects
    static func selectionPath(for rects: [CGRect],
                              cornerRadius: CGFloat) -> Path {
        var finalPath = Path()
        // initial path
        for rect in rects {
            let shape = RoundedRectangle(cornerRadius: cornerRadius,
                                         style: .continuous)
                .path(in: rect)
            finalPath = finalPath.union(shape)
        }
        // corner-fill paths
        for rect in junctionRects(for: rects,
                                   cornerRadius: cornerRadius) {
            let corner = Path(rect)
            finalPath = finalPath.union(corner)
        }
        return finalPath
    }

    /// Plain strips across each shared edge -- used to fill corner notches
    static func junctionRects(for rects: [CGRect],
                              cornerRadius: CGFloat) -> [CGRect] {
        var finalRects: [CGRect] = []
        // one rect at a time
        for upperRect in rects {
            // need to find the rect directly below this one
            for lowerRect in rects {
                // make sure the pairs are touching, otherwise skip
                guard upperRect.maxY == lowerRect.minY else { continue }

                // build shared strip (horizontal band between where upper's bottom meets lower's top)
                // then save it and continue
                let left = max(upperRect.minX, lowerRect.minX) // larger minX
                let right = min(upperRect.maxX, lowerRect.maxX) // smaller maxX

                // make sure lowerRight is actually to the right of lowerLeftz
                guard left < right else { continue }

                // top is (shared edge - (2 * cornerRadius))
                let top = min(upperRect.maxY, lowerRect.minY) - (2 * cornerRadius)
                // bottom is (shared edge + 8)
                let bottom = max(upperRect.maxY, lowerRect.minY) + (2 * cornerRadius)

                let rect = CGRect(x: left, y: top, width: right - left, height: bottom - top)
                finalRects.append(rect)
            }
        }
        return finalRects
    }

    /// Bridge only toward selected lines
    static func bridgedRects(lines: [CGRect],
                             selections: [CGRect?]) -> [CGRect] {
        var finalRects: [CGRect] = []

        // loop over index+selection rather than individual elements
        // (index is needed for i-1 and i+1)
        for (index, selection) in zip(lines.indices, selections) {
            // make sure a selection exists
            guard let selection else { continue }

            // sanity check
            precondition(lines.count == selections.count,
                         "selections and lines must be equal lengths")

            // a neighbor only counts when it exists and is also selected
            let hasAbove = index > lines.startIndex && selections[index - 1] != nil
            let hasBelow = index + 1 < lines.endIndex && selections[index + 1] != nil

            // build the final bridged rect
            finalRects.append(bridgedRect(selection,
                                          line: lines[index],
                                          lineAbove: hasAbove ? lines[index - 1] : nil,
                                          lineBelow: hasBelow ? lines[index + 1] : nil))
        }

        return finalRects
    }

    /// Radius a circle at origin needs to cover everything the reveal adds to the settled selection
    ///
    /// Settled rects that didn't change are skipped, so a big selection doesn't speed up the reveal
    static func revealRadius(from origin: CGPoint,
                             selected: [CGRect],
                             settled: [CGRect],
                             cornerRadius: CGFloat) -> CGFloat {
        var maxRadius: CGFloat = 0

        for rect in selected where !settled.contains(rect) {
            // junction strips reach (2 * cornerRadius) into the lines above/below
            let area = rect.insetBy(dx: 0, dy: -2 * cornerRadius)

            // farthest corner = farthest edge on each axis
            let dx = max(abs(area.minX - origin.x), abs(area.maxX - origin.x))
            let dy = max(abs(area.minY - origin.y), abs(area.maxY - origin.y))
            maxRadius = max(maxRadius, hypot(dx, dy))
        }

        return maxRadius
    }

    // MARK: Functions (Private)

    /// Outline inside selection's edge (w/ shaded moving pulse)
    /// The outline holds still while selectionTime is nil
    private func strokeSelectionOutline(_ path: Path,
                                        in ctx: GraphicsContext) {
        // light mode darkens the fill color, dark mode brightens it
        let isDark = ctx.environment.colorScheme == .dark
        let edgeColor = isDark ? Color.white : Color(red: 0.30, green: 0.24, blue: 0.19)

        // how much edgeColor to mix in at rest and at the pulse's peak
        let rest: Float = isDark ? 0.05 : 0.12
        let peak: Float = isDark ? 0.42 : 0.60
        let still = (rest + peak) / 2

        let shader = ShaderLibrary.selectionEdge(.float(selectionTime ?? 0),
                                                 .color(.readerVerseSelection),
                                                 .color(edgeColor),
                                                 selectionTime == nil
                                                     ? .float2(still, still)
                                                     : .float2(rest, peak))

        // strokes are centered on the path, so draw double width and clip away the outer half
        var inside = ctx
        inside.clip(to: path)
        inside.stroke(path,
                      with: .shader(shader),
                      lineWidth: 2 * Self.selectionOutlineWidth)
    }

    /// Visible width of the selection outline (points)
    private static let selectionOutlineWidth: CGFloat = 1.5

    /// Contiguous runs on one line sharing a verse number, merged into a single rect
    private struct VerseSegment {
        let number: Int
        var rect: CGRect
    }

    private func segments(in line: Text.Layout.Line) -> [VerseSegment] {
        var result: [VerseSegment] = []
        for run in line {
            // Unattributed runs (labels, markers) don't break a segment; a number change does
            guard let number = run[VerseNumberAttribute.self]?.number else { continue }
            let rect = run.typographicBounds.rect
            if let last = result.last, last.number == number {
                result[result.count - 1].rect = last.rect.union(rect)
            } else {
                result.append(VerseSegment(number: number, rect: rect))
            }
        }
        return result
    }

    /// Create a CGRect for a Verse Label
    ///
    /// Width covers the label's glyphs minus its trailing space;
    /// top + height come from a body-text run on the same line (line rect as fallback)
    private func cgRect(for run: Text.Layout.Run,
                        in line: Text.Layout.Line) -> CGRect {
        // Labels are built as "<number> "; drop the trailing space glyph
        let glyphs = run.count > 1 ? run[run.startIndex..<(run.endIndex - 1)] : run[...]
        let glyphRect = glyphs.typographicBounds.rect

        // Find closest text run and use that for the height rather than full line
        let bodyRect = line.first { $0[VerseNumberAttribute.self] != nil }?
            .typographicBounds.rect ?? line.typographicBounds.rect

        // Horizontal breathing room so the number doesn't touch the bookmark's edges;
        // small enough to stay within the spaces on either side of the label
        let padding = Self.bookmarkHorizontalPadding

        return CGRect(x: glyphRect.minX - padding,
                      y: bodyRect.minY,
                      width: glyphRect.width + padding * 2,
                      height: bodyRect.height)
    }

    /// Space between the verse number and each side of its bookmark (points)
    private static let bookmarkHorizontalPadding: CGFloat = 2

    /// Bookmark shape: a rectangle with a V-notch cut into the bottom edge
    private func bookmarkPath(in rect: CGRect) -> Path {
        let notchDepth = min(rect.width * 0.35, rect.height * 0.25)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - notchDepth))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
