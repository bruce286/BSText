//
//  BSLayoutSnapshot+Geometry.swift
//  BSTextCore
//
//  Binary-search O(log P + R) hit-testing, BiDi selection rects, and Emoji-safe caret geometry.
//

import Foundation
import CoreText
import CoreGraphics

public extension BSLayoutSnapshot {

    /// Binary search for the paragraph whose vertical span contains `y` (container coordinates).
    nonisolated func paragraphIndex(containingY y: CGFloat) -> Int? {
        guard !paragraphs.isEmpty else { return nil }
        let topInset = container.insets.top
        let localY = y - topInset
        var lo = 0
        var hi = paragraphs.count - 1
        var best = 0
        while lo <= hi {
            let mid = (lo + hi) >> 1
            let p = paragraphs[mid]
            let pTop = p.originY - (p.lines.first?.ascent ?? 0)
            let pBottom = pTop + max(p.height, 0)
            if localY < pTop {
                hi = mid - 1
            } else if localY > pBottom {
                best = mid
                lo = mid + 1
            } else {
                return mid
            }
        }
        return min(max(0, best), paragraphs.count - 1)
    }

    /// Binary search for the contiguous paragraph index range intersecting `rect` vertically.
    nonisolated func paragraphRange(intersecting rect: CGRect) -> Range<Int>? {
        guard !paragraphs.isEmpty else { return nil }
        let minLocalY = rect.minY - container.insets.top
        let maxLocalY = rect.maxY - container.insets.top

        // Find first paragraph whose bottom >= minLocalY.
        var lo = 0
        var hi = paragraphs.count
        while lo < hi {
            let mid = (lo + hi) >> 1
            let p = paragraphs[mid]
            let pTop = p.originY - (p.lines.first?.ascent ?? 0)
            let pBottom = pTop + max(p.height, 0)
            if pBottom < minLocalY {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        let start = lo
        if start >= paragraphs.count {
            return nil
        }

        // Find first paragraph whose top > maxLocalY.
        lo = start
        hi = paragraphs.count
        while lo < hi {
            let mid = (lo + hi) >> 1
            let p = paragraphs[mid]
            let pTop = p.originY - (p.lines.first?.ascent ?? 0)
            if pTop <= maxLocalY {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        let end = lo
        return start < end ? (start..<end) : nil
    }

    /// Locates the paragraph and line fragment closest to `point` in O(log P + R).
    nonisolated func lineLocation(at point: CGPoint) -> (paragraphIndex: Int, localLineIndex: Int, line: BSLineFragment)? {
        guard let pIdx = paragraphIndex(containingY: point.y) else { return nil }
        let paragraph = paragraphs[pIdx]
        guard !paragraph.lines.isEmpty else { return nil }

        var bestIdx = 0
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for (idx, line) in paragraph.lines.enumerated() {
            let bounds = paragraph.globalBounds(for: line, insets: container.insets)
            if bounds.contains(point) {
                return (pIdx, idx, line)
            }
            let d = BSTextCoreUtilities.distance(from: point, to: bounds)
            if d < bestDistance {
                bestDistance = d
                bestIdx = idx
            }
        }
        return (pIdx, bestIdx, paragraph.lines[bestIdx])
    }

    /// Maps a point to the nearest UTF-16 offset snapped away from Emoji/ZWJ grapheme cluster interiors.
    nonisolated func utf16Offset(at point: CGPoint, inPlainText plainText: String) -> Int? {
        guard let (pIdx, _, line) = lineLocation(at: point) else { return nil }
        let paragraph = paragraphs[pIdx]
        let origin = paragraph.globalBaselinePosition(for: line, insets: container.insets)
        let localPoint = CGPoint(x: point.x - origin.x, y: 0)
        let ctIdx = CTLineGetStringIndexForPosition(line.ctLine.ctLine, localPoint)
        let globalOffset: Int
        if ctIdx == kCFNotFound {
            globalOffset = paragraph.globalStringRange(for: line).location
        } else {
            globalOffset = paragraph.ctStringOffset() + ctIdx
        }
        return Self.snapToGraphemeBoundary(offset: globalOffset, in: plainText)
    }

    /// Returns the caret rect for a UTF-16 offset snapped safely to grapheme cluster boundaries.
    nonisolated func caretRect(forUTF16Offset offset: Int, inPlainText plainText: String) -> CGRect? {
        guard !paragraphs.isEmpty else { return nil }
        let safeOffset = Self.snapToGraphemeBoundary(offset: offset, in: plainText)

        // Binary search paragraph containing safeOffset.
        var lo = 0
        var hi = paragraphs.count - 1
        var pIdx = paragraphs.count - 1
        while lo <= hi {
            let mid = (lo + hi) >> 1
            let r = paragraphs[mid].stringRange
            if safeOffset < r.location {
                hi = mid - 1
            } else if safeOffset > r.location + r.length {
                lo = mid + 1
            } else {
                pIdx = mid
                break
            }
        }

        let paragraph = paragraphs[pIdx]
        guard !paragraph.lines.isEmpty else { return nil }
        let ctBase = paragraph.ctStringOffset()
        var targetLine = paragraph.lines[paragraph.lines.count - 1]
        for line in paragraph.lines {
            let gr = paragraph.globalStringRange(for: line)
            if safeOffset >= gr.location && safeOffset <= gr.location + gr.length {
                targetLine = line
                break
            }
        }
        let localIndex = max(0, safeOffset - ctBase)
        let xOffset = CTLineGetOffsetForStringIndex(targetLine.ctLine.ctLine, localIndex, nil)
        let origin = paragraph.globalBaselinePosition(for: targetLine, insets: container.insets)
        let height = max(1, targetLine.ascent + targetLine.descent)
        return CGRect(x: origin.x + xOffset, y: origin.y - targetLine.ascent, width: 1.5, height: height)
    }

    /// Computes visual selection rects supporting BiDi mixed LTR/RTL runs via per-`CTRun` segmentation.
    nonisolated func selectionRects(for range: NSRange, inPlainText plainText: String) -> [CGRect] {
        guard range.location != NSNotFound, range.length > 0, !paragraphs.isEmpty else { return [] }
        let totalLen = plainText.utf16.count
        let clampedStart = Self.snapToGraphemeBoundary(offset: max(0, min(range.location, totalLen)), in: plainText)
        let clampedEnd = Self.snapToGraphemeBoundary(offset: max(clampedStart, min(range.location + range.length, totalLen)), in: plainText)
        let targetRange = NSRange(location: clampedStart, length: clampedEnd - clampedStart)
        guard targetRange.length > 0 else { return [] }

        var rects = [CGRect]()
        for paragraph in paragraphs {
            let pRange = paragraph.stringRange.nsRange
            if NSIntersectionRange(pRange, targetRange).length == 0 {
                if pRange.location > targetRange.location + targetRange.length {
                    break
                }
                continue
            }
            let ctBase = paragraph.ctStringOffset()
            for line in paragraph.lines {
                let globalLineRange = paragraph.globalStringRange(for: line)
                let inter = NSIntersectionRange(globalLineRange, targetRange)
                guard inter.length > 0 else { continue }
                let origin = paragraph.globalBaselinePosition(for: line, insets: container.insets)
                let lineTop = origin.y - line.ascent
                let lineHeight = max(1, line.ascent + line.descent)

                let cfRuns = CTLineGetGlyphRuns(line.ctLine.ctLine)
                let runCount = CFArrayGetCount(cfRuns)
                var hasLTR = false
                var hasRTL = false
                for r in 0..<runCount {
                    let run = Unmanaged<CTRun>.fromOpaque(CFArrayGetValueAtIndex(cfRuns, r)).takeUnretainedValue()
                    if CTRunGetStatus(run).contains(.rightToLeft) {
                        hasRTL = true
                    } else {
                        hasLTR = true
                    }
                }

                if !(hasLTR && hasRTL) {
                    let sIdx = max(0, inter.location - ctBase)
                    let eIdx = max(sIdx, inter.location + inter.length - ctBase)
                    let x0 = CTLineGetOffsetForStringIndex(line.ctLine.ctLine, sIdx, nil)
                    let x1 = CTLineGetOffsetForStringIndex(line.ctLine.ctLine, eIdx, nil)
                    let minX = min(x0, x1)
                    let width = max(0, abs(x1 - x0))
                    if width > 0 {
                        rects.append(CGRect(x: origin.x + minX, y: lineTop, width: width, height: lineHeight))
                    }
                    continue
                }

                // Mixed BiDi line: compute each CTRun's visual [minX, maxX] directly from glyph
                // positions/advances so BiDi boundary caret jumps cannot collapse or merge RTL runs.
                var lineSegments: [(rect: CGRect, isRTL: Bool)] = []
                for r in 0..<runCount {
                    let run = Unmanaged<CTRun>.fromOpaque(CFArrayGetValueAtIndex(cfRuns, r)).takeUnretainedValue()
                    let rCF = CTRunGetStringRange(run)
                    let rGlobal = NSRange(location: ctBase + rCF.location, length: rCF.length)
                    let rInter = NSIntersectionRange(rGlobal, inter)
                    guard rInter.length > 0 else { continue }
                    let localStart = max(0, rInter.location - ctBase)
                    let localEnd = max(localStart, rInter.location + rInter.length - ctBase)
                    guard let (runMinX, runMaxX) = Self.visualXSpan(
                        in: run,
                        runRange: rCF,
                        selectionStart: localStart,
                        selectionEnd: localEnd
                    ) else { continue }
                    let minX = origin.x + runMinX
                    let width = runMaxX - runMinX
                    guard width > 0 else { continue }
                    let segRect = CGRect(x: minX, y: lineTop, width: width, height: lineHeight)
                    let isRTL = CTRunGetStatus(run).contains(.rightToLeft)
                    lineSegments.append((segRect, isRTL))
                }
                lineSegments.sort { $0.rect.minX < $1.rect.minX }
                var merged: [(rect: CGRect, isRTL: Bool)] = []
                for seg in lineSegments {
                    if let last = merged.last,
                       last.isRTL == seg.isRTL,
                       abs(last.rect.maxX - seg.rect.minX) <= 0.5 {
                        merged[merged.count - 1].rect = last.rect.union(seg.rect)
                    } else {
                        merged.append(seg)
                    }
                }
                rects.append(contentsOf: merged.map(\.rect))
            }
        }
        return rects
    }

    private static func visualXSpan(
        in run: CTRun,
        runRange: CFRange,
        selectionStart: Int,
        selectionEnd: Int
    ) -> (minX: CGFloat, maxX: CGFloat)? {
        let glyphCount = CTRunGetGlyphCount(run)
        guard glyphCount > 0 else { return nil }
        let fullRange = CFRangeMake(0, glyphCount)
        var positions = [CGPoint](repeating: .zero, count: glyphCount)
        var advances = [CGSize](repeating: .zero, count: glyphCount)
        CTRunGetPositions(run, fullRange, &positions)
        CTRunGetAdvances(run, fullRange, &advances)

        let runStart = runRange.location
        let runEnd = runRange.location + runRange.length
        let isFullRun = selectionStart <= runStart && selectionEnd >= runEnd

        var clusterEndByStart: [CFIndex: CFIndex] = [:]
        var indices: [CFIndex] = []
        if !isFullRun {
            indices = [CFIndex](repeating: 0, count: glyphCount)
            CTRunGetStringIndices(run, fullRange, &indices)
            let sortedUnique = Array(Set(indices)).sorted()
            clusterEndByStart.reserveCapacity(sortedUnique.count)
            for i in 0..<sortedUnique.count {
                clusterEndByStart[sortedUnique[i]] = (i + 1 < sortedUnique.count) ? sortedUnique[i + 1] : runEnd
            }
        }

        var minX = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude
        var matched = false
        for g in 0..<glyphCount {
            if !isFullRun {
                let cStart = indices[g]
                let cEnd = clusterEndByStart[cStart] ?? (cStart + 1)
                if cEnd <= selectionStart || cStart >= selectionEnd {
                    continue
                }
            }
            let x0 = positions[g].x
            let x1 = x0 + advances[g].width
            minX = min(minX, min(x0, x1))
            maxX = max(maxX, max(x0, x1))
            matched = true
        }
        return matched && maxX > minX ? (minX, maxX) : nil
    }

    nonisolated func highlightRegion(at point: CGPoint) -> BSHighlightRegion? {
        for region in highlights {
            if region.visualRects.contains(where: { $0.contains(point) }) {
                return region
            }
        }
        return nil
    }

    nonisolated func attachmentPlacement(at point: CGPoint) -> BSAttachmentPlacement? {
        for placement in attachments {
            if placement.rect.contains(point) {
                return placement
            }
        }
        return nil
    }

    private static func snapToGraphemeBoundary(offset: Int, in plainText: String) -> Int {
        let nsStr = plainText as NSString
        let len = nsStr.length
        if offset <= 0 { return 0 }
        if offset >= len { return len }
        let clusterRange = nsStr.rangeOfComposedCharacterSequence(at: offset)
        if offset == clusterRange.location || offset == clusterRange.location + clusterRange.length {
            return offset
        }
        let distToStart = offset - clusterRange.location
        let distToEnd = (clusterRange.location + clusterRange.length) - offset
        return distToStart <= distToEnd ? clusterRange.location : (clusterRange.location + clusterRange.length)
    }

    // MARK: - Baseline Geometry (RFC-04)

    /// Y coordinate (from top of layout bounds) of the first visible line's baseline.
    var firstLineBaselineY: CGFloat? {
        guard let firstParagraph = paragraphs.first(where: { !$0.lines.isEmpty }),
              let firstLine = firstParagraph.lines.first else {
            return nil
        }
        return firstParagraph.globalBaselinePosition(for: firstLine, insets: container.insets).y
    }

    /// Y coordinate (from top of layout bounds) of the last visible line's baseline.
    var lastLineBaselineY: CGFloat? {
        if needTruncation, let tLine = truncatedLine {
            return container.insets.top + truncatedLineParagraphOffset.y + tLine.localBaselinePosition.y
        }
        guard let lastParagraph = paragraphs.last(where: { !$0.lines.isEmpty }),
              let lastLine = lastParagraph.lines.last else {
            return nil
        }
        return lastParagraph.globalBaselinePosition(for: lastLine, insets: container.insets).y
    }
}
