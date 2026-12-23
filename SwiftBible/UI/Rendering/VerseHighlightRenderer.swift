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

    /// Theme's extra highlight dimming in dark mode (see ReaderTheme.darkHighlightOpacity)
    @AnimatableIgnored // this is not animated
    var darkHighlightOpacity: Double = 1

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

        // persisted highlights, drawn once the selection's circle is known
        var highlights: [HighlightStroke] = []

        // very first revealing segment (nil = nothing to reveal); fallback origin for the tap animation
        var firstRevealingRect: CGRect?

        // Text.Layout is a collection of lines
        // each line is a collection of runs
        // 1. Backgrounds for ALL lines before any text, so the outline + glyphs always sit above every fill
        for (lineIndex, line) in layout.enumerated() {
            lineRects.append(line.typographicBounds.rect)
            var selectedRect: CGRect?
            var settledRect: CGRect?
            var fadingRect: CGRect?

            // One rounded rect per verse segment on this line
            for segment in segments(in: line) {
                let number = segment.number
                let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .path(in: segment.rect)

                // shared by highlight strokes + selection, so a selection always covers the stroke
                let paddedRect = Self.paddedRect(segment.rect,
                                                 isFollowedByRun: segment.isFollowedByRun)

                if activelySpeakingVerses?.contains(number) == true {
                    speakingOutline = speakingOutline.union(shape)
                }
                if fadingSpeakingVerses?.contains(number) == true {
                    fadingSpeakingOutline = fadingSpeakingOutline.union(shape)
                }

                if let highlightColor = persistedHighlights[number] {
                    highlights.append(HighlightStroke(number: number,
                                                      lineIndex: lineIndex,
                                                      rect: paddedRect,
                                                      flatShape: shape,
                                                      color: highlightColor))
                }

                // Collect selection segments; merged into one rect per line per state
                let isRevealing = revealingVerses?.contains(number) == true
                let isSettled = settledVerses?.contains(number) == true
                if isRevealing, firstRevealingRect == nil {
                    firstRevealingRect = segment.rect
                }
                if isRevealing || isSettled {
                    selectedRect = selectedRect?.union(paddedRect) ?? paddedRect
                }
                if isSettled {
                    settledRect = settledRect?.union(paddedRect) ?? paddedRect
                }
                if fadingVerses?.contains(number) == true {
                    fadingRect = fadingRect?.union(paddedRect) ?? paddedRect
                }
            }

            selectedRects.append(selectedRect)
            settledRects.append(settledRect)
            fadingRects.append(fadingRect)
        }

        // Selection fills: one joined path per state, drawn above persisted highlights
        let bridgedSettledRects = Self.bridgedRects(lines: lineRects, selections: settledRects)

        // TAP ANIMATION
        // Fill the WHOLE selection (settled + revealing) as one path, clipped to a growing circle,
        // so new verses are already joined to settled ones (incl. the verse number between them)
        // (only calculated here; filled after the highlights below)
        var reveal: (rects: [CGRect], path: Path, circle: Path)?
        if let firstRevealingRect {
            let bridgedSelectedRects = Self.bridgedRects(lines: lineRects, selections: selectedRects)

            // our provided tapOrigin OR the very first revealing rect (fallback)
            let origin = tapOrigin ?? CGPoint(x: firstRevealingRect.minX, y: firstRevealingRect.midY)
            let maxRadius = Self.revealRadius(from: origin,
                                              selected: bridgedSelectedRects,
                                              settled: bridgedSettledRects,
                                              cornerRadius: Self.selectionCornerRadius)

            // FIX: iOS 26.x drops ellipse-in animation when radius < 1
            let r: CGFloat = max(progress * maxRadius, 1)
            let circlePath = Path(ellipseIn: CGRect(x: origin.x - r,
                                                    y: origin.y - r,
                                                    width: 2*r,
                                                    height: 2*r))

            reveal = (rects: bridgedSelectedRects,
                      path: Self.selectionPath(for: bridgedSelectedRects,
                                               cornerRadius: Self.selectionCornerRadius),
                      circle: circlePath)
        }

        // Persisted highlights, below the selection
        drawHighlights(highlights, revealCircle: reveal?.circle, in: ctx)

        // Revealing verses, clipped to the circle
        if let reveal {
            var masked = ctx
            masked.clip(to: reveal.circle)
            masked.fill(reveal.path,
                        with: .color(.readerVerseSelection))
        }

        // Settled verses stay filled (no clip)
        let settledPath = Self.selectionPath(for: bridgedSettledRects,
                                             cornerRadius: Self.selectionCornerRadius)
        if !settledPath.isEmpty {
            ctx.fill(settledPath,
                     with: .color(.readerVerseSelection))
        }

        // Selection outline, above both fills
        // - inside the circle: outline of the whole joined selection
        // - outside the circle: outline of the settled verses only
        // so the old edge between settled + new verses disappears as the circle passes over it
        if let reveal, progress >= 1 {
            // reveal is done: one outline, no clipping (this is redrawn for every pulse frame)
            drawSelectionOutline(of: reveal.rects, in: ctx)
        } else if let reveal {
            var insideCircle = ctx
            insideCircle.clip(to: reveal.circle)
            drawSelectionOutline(of: reveal.rects, in: insideCircle)

            if !settledPath.isEmpty {
                var outsideCircle = ctx
                outsideCircle.clip(to: reveal.circle, options: .inverse)
                drawSelectionOutline(of: bridgedSettledRects, in: outsideCircle)
            }
        } else if !settledPath.isEmpty {
            drawSelectionOutline(of: bridgedSettledRects, in: ctx)
        }

        let bridgedFadingRects = Self.bridgedRects(lines: lineRects, selections: fadingRects)
        let fadingPath = Self.selectionPath(for: bridgedFadingRects,
                                            cornerRadius: Self.selectionCornerRadius)
        if !fadingPath.isEmpty {
            var faded = ctx
            faded.opacity *= fadeProgress
            faded.fill(fadingPath,
                       with: .color(.readerVerseSelection))
            drawSelectionOutline(of: bridgedFadingRects, in: faded)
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

    /// Compile this renderer's shaders ahead of time, so the first highlight/selection doesn't stutter
    static func compileShaders() async {
        let shaders = [highlightShader(color: .yellow, seed: 0),
                       selectionEdgeShader(time: 0, edgeColor: .white, range: 0...1)]

        for shader in shaders {
            // best effort: SwiftUI still compiles on first use if this fails
            try? await shader.compile(as: .shapeStyle)
        }
    }

    /// Widen a verse segment so its highlight/selection edges don't touch the letters
    ///
    /// When something follows on the same line (usually the next verse number), the right edge
    /// stays put: the segment already ends with a space there
    static func paddedRect(_ segment: CGRect,
                           isFollowedByRun: Bool) -> CGRect {
        CGRect(x: segment.minX - horizontalPadding,
               y: segment.minY,
               width: segment.width + horizontalPadding * (isFollowedByRun ? 1 : 2),
               height: segment.height)
    }

    /// Space added beside highlighted/selected text (points)
    static let horizontalPadding: CGFloat = 3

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

    /// One rounded shape per group of touching rects
    ///
    /// Corners are calculated directly instead of using Path.union: SwiftUI postpones combining
    /// paths until rendering, where it was most of the cost of every selection pulse frame
    static func selectionPath(for rects: [CGRect],
                              cornerRadius: CGFloat) -> Path {
        var path = Path()
        for corners in selectionCorners(for: rects) {
            addLoop(corners, cornerRadius: cornerRadius, to: &path)
        }
        return path
    }

    /// The band just inside selectionPath's edge; fill it with the even-odd rule
    static func selectionOutline(for rects: [CGRect],
                                 cornerRadius: CGFloat,
                                 width: CGFloat) -> Path {
        var path = Path()
        for corners in selectionCorners(for: rects) {
            // even-odd: the area between the outer and inner loop is filled, the middle isn't
            addLoop(corners, cornerRadius: cornerRadius, to: &path)
            addLoop(insetCorners(corners, by: width),
                    cornerRadius: max(cornerRadius - width, 0),
                    to: &path)
        }
        return path
    }

    /// Corner points (clockwise) around each group of rects that touch top-to-bottom
    ///
    /// Rects belong together when one ends where the next starts and they share some x range
    static func selectionCorners(for rects: [CGRect]) -> [[CGPoint]] {
        var groups: [[CGRect]] = []

        for rect in rects.sorted(by: { $0.minY < $1.minY }) {
            // tolerance: y + height can round slightly differently than the next rect's y
            if let above = groups.last?.last,
               abs(above.maxY - rect.minY) < 0.01,
               max(above.minX, rect.minX) < min(above.maxX, rect.maxX) {
                groups[groups.count - 1].append(rect)
            } else {
                groups.append([rect])
            }
        }

        return groups.map { group in
            var right: [CGPoint] = [] // top to bottom
            var left: [CGPoint] = [] // top to bottom

            for (index, rect) in group.enumerated() {
                // neighbors use the exact same y for their shared edge
                let bottom = index + 1 < group.count ? group[index + 1].minY : rect.maxY
                right += [CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: bottom)]
                left += [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.minX, y: bottom)]
            }

            return withoutStraightPoints(right + left.reversed())
        }
    }

    /// Drop points where the edge doesn't turn (neighboring lines that start/end at the same x)
    private static func withoutStraightPoints(_ points: [CGPoint]) -> [CGPoint] {
        var result: [CGPoint] = []

        for point in points where result.last != point {
            // the previous point sits on a straight line between its neighbors
            if result.count >= 2 {
                let last = result[result.count - 1]
                let beforeLast = result[result.count - 2]
                if (beforeLast.x == last.x && last.x == point.x)
                    || (beforeLast.y == last.y && last.y == point.y) {
                    result.removeLast()
                }
            }
            result.append(point)
        }

        return result
    }

    /// Move every edge of a clockwise corner loop inward
    private static func insetCorners(_ corners: [CGPoint],
                                     by distance: CGFloat) -> [CGPoint] {
        corners.indices.map { index in
            let corner = corners[index]
            let incoming = direction(from: corners[(index + corners.count - 1) % corners.count], to: corner)
            let outgoing = direction(from: corner, to: corners[(index + 1) % corners.count])

            // clockwise w/ y pointing down: inward is a quarter turn clockwise from the direction
            return CGPoint(x: corner.x - distance * (incoming.dy + outgoing.dy),
                           y: corner.y + distance * (incoming.dx + outgoing.dx))
        }
    }

    /// Add a clockwise corner loop: outer corners rounded, inner corners sharp
    private static func addLoop(_ corners: [CGPoint],
                                cornerRadius: CGFloat,
                                to path: inout Path) {
        for index in corners.indices {
            let previous = corners[(index + corners.count - 1) % corners.count]
            let corner = corners[index]
            let next = corners[(index + 1) % corners.count]
            let incoming = direction(from: previous, to: corner)
            let outgoing = direction(from: corner, to: next)

            // positive = right turn = outer corner; limited so 2 roundings fit on a short edge
            let isOuter = incoming.dx * outgoing.dy - incoming.dy * outgoing.dx > 0
            let radius = isOuter
                ? min(cornerRadius,
                      hypot(corner.x - previous.x, corner.y - previous.y) / 2,
                      hypot(next.x - corner.x, next.y - corner.y) / 2)
                : 0

            let start = CGPoint(x: corner.x - incoming.dx * radius,
                                y: corner.y - incoming.dy * radius)
            if index == corners.startIndex {
                path.move(to: start)
            } else {
                path.addLine(to: start)
            }
            if radius > 0 {
                path.addArc(tangent1End: corner, tangent2End: next, radius: radius)
            }
        }
        path.closeSubpath()
    }

    /// Unit direction between 2 corners; edges are always horizontal or vertical
    private static func direction(from start: CGPoint,
                                  to end: CGPoint) -> CGVector {
        if start.y == end.y {
            CGVector(dx: end.x > start.x ? 1 : -1, dy: 0)
        } else {
            CGVector(dx: 0, dy: end.y > start.y ? 1 : -1)
        }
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
            // a changed line can also square off/round the corners of the lines above/below it
            let area = rect.insetBy(dx: 0, dy: -cornerRadius)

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
    private func drawSelectionOutline(of rects: [CGRect],
                                      in ctx: GraphicsContext) {
        // light mode darkens the fill color, dark mode brightens it
        let isDark = ctx.environment.colorScheme == .dark
        let edgeColor = isDark ? Color.white : Color(red: 0.30, green: 0.24, blue: 0.19)

        // how much edgeColor to mix in at rest and at the pulse's peak
        let rest: Float = isDark ? 0.05 : 0.12
        let peak: Float = isDark ? 0.42 : 0.60
        let still = (rest + peak) / 2

        let shader = Self.selectionEdgeShader(time: selectionTime ?? 0,
                                              edgeColor: edgeColor,
                                              range: selectionTime == nil ? still...still : rest...peak)

        ctx.fill(Self.selectionOutline(for: rects,
                                       cornerRadius: Self.selectionCornerRadius,
                                       width: Self.selectionOutlineWidth),
                 with: .shader(shader),
                 style: FillStyle(eoFill: true))
    }

    private static func selectionEdgeShader(time: Float,
                                            edgeColor: Color,
                                            range: ClosedRange<Float>) -> Shader {
        ShaderLibrary.selectionEdge(.float(time),
                                    .color(.readerVerseSelection),
                                    .color(edgeColor),
                                    .float2(range.lowerBound, range.upperBound))
    }

    /// One persisted highlight: one verse on one line
    private struct HighlightStroke {
        let number: Int
        let lineIndex: Int
        /// Same sides as the selection's rect
        let rect: CGRect
        /// Used instead of the hand-drawn stroke when Increase Contrast is on
        let flatShape: Path
        let color: VerseAnnotationHighlightColor
    }

    /// Draw persisted highlights as hand-drawn marker strokes (VerseHighlight.metal)
    ///
    /// Strokes are left out where the selection covers them; otherwise their wavy edges
    /// could show around it
    private func drawHighlights(_ highlights: [HighlightStroke],
                                revealCircle: Path?,
                                in ctx: GraphicsContext) {
        let opacity = highlightOpacity(in: ctx)
        let isIncreasedContrast = ctx.environment.colorSchemeContrast == .increased

        for highlight in highlights {
            // already covered by the selection
            if settledVerses?.contains(highlight.number) == true { continue }

            var highlightCtx = ctx
            if revealingVerses?.contains(highlight.number) == true, let revealCircle {
                // selection is growing over it
                highlightCtx.clip(to: revealCircle, options: .inverse)
            } else if fadingVerses?.contains(highlight.number) == true {
                // selection is fading out above it
                highlightCtx.opacity *= 1 - fadeProgress
            }

            let color = highlight.color.uiColor.opacity(opacity)

            // Increase Contrast: plain fill, no ink texture behind text
            guard !isIncreasedContrast else {
                highlightCtx.fill(highlight.flatShape, with: .color(color))
                continue
            }

            // different seed per verse + line so strokes don't repeat
            let shader = Self.highlightShader(color: color,
                                              seed: highlight.number * 7 + highlight.lineIndex)

            // extra height gives the wavy top/bottom edges room; the sides are already padded
            let bounds = highlight.rect.insetBy(dx: 0, dy: -Self.strokeEdgeRoom)
            highlightCtx.fill(Path(bounds),
                              with: .shader(shader, bounds: bounds))
        }
    }

    private static func highlightShader(color: Color,
                                        seed: Int) -> Shader {
        ShaderLibrary.highlightMarker(.boundingRect,
                                      .color(color),
                                      .float(Float(seed)),
                                      .float2(horizontalPadding, strokeEdgeRoom))
    }

    /// Space above + below a highlight stroke for its wavy edges (points)
    private static let strokeEdgeRoom: CGFloat = 3

    /// Persisted highlight opacity for this view + theme + system contrast setting
    private func highlightOpacity(in ctx: GraphicsContext) -> Double {
        guard ctx.environment.colorScheme == .dark else {
            return opacity
        }

        // Increase Contrast: darker fill behind light text
        let contrastOpacity = ctx.environment.colorSchemeContrast == .increased ? 0.65 : 1
        return opacity * darkHighlightOpacity * contrastOpacity
    }

    /// Rounding of the selection's outer corners (points)
    private static let selectionCornerRadius: CGFloat = 4

    /// Visible width of the selection outline (points)
    private static let selectionOutlineWidth: CGFloat = 1.5

    /// Contiguous runs on one line sharing a verse number, merged into a single rect
    private struct VerseSegment {
        let number: Int
        var rect: CGRect
        /// Does anything (verse number, footnote marker, next verse) come after this on the line?
        var isFollowedByRun = false
    }

    private func segments(in line: Text.Layout.Line) -> [VerseSegment] {
        var result: [VerseSegment] = []
        for run in line {
            // Unattributed runs (labels, markers) don't break a segment; a number change does
            guard let number = run[VerseNumberAttribute.self]?.number else {
                if !result.isEmpty {
                    result[result.count - 1].isFollowedByRun = true
                }
                continue
            }
            let rect = run.typographicBounds.rect
            if let last = result.last, last.number == number {
                result[result.count - 1].rect = last.rect.union(rect)
                result[result.count - 1].isFollowedByRun = false
            } else {
                if !result.isEmpty {
                    result[result.count - 1].isFollowedByRun = true
                }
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
