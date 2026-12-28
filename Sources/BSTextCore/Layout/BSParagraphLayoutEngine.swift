//
//  BSParagraphLayoutEngine.swift
//  BSTextCore
//
//  0.0000pt-precision paragraph-fragment incremental CoreText typesetting engine.
//

import Foundation
import CoreText
import CoreGraphics
import os

/// Pure CoreText paragraph-fragment layout engine with side-table sanitization and O(1) suffix shifting.
public enum BSParagraphLayoutEngine {
    private static let snapshotIDCounter = OSAllocatedUnfairLock<UInt64>(initialState: 0)

    private static func nextSnapshotID() -> UInt64 {
        return snapshotIDCounter.withLock { value in
            value &+= 1
            return value
        }
    }

    private struct SanitizedAttachmentEntry {
        let index: Int
        let id: BSAttachmentID?
        let spec: BSAttachmentSpec?
    }

    private static let strippedKeys: [NSAttributedString.Key] = [
        NSAttributedString.Key(rawValue: TextAttribute.textHighlightAttributeName),
        NSAttributedString.Key(rawValue: "BSTextHighlightSpec"),
        NSAttributedString.Key(rawValue: TextAttribute.textAttachmentAttributeName),
        NSAttributedString.Key(rawValue: "BSTextAttachmentSpec")
    ]

    private static let discontinuousKeysForSentinel: [NSAttributedString.Key] = [
        NSAttributedString.Key(rawValue: kCTRunDelegateAttributeName as String),
        NSAttributedString.Key(rawValue: kCTRubyAnnotationAttributeName as String),
        NSAttributedString.Key.bsAttachmentIndex
    ]

    // MARK: - Public Entry Points

    public static func layout(
        text: NSAttributedString,
        range: NSRange? = nil,
        container: BSContainerSpec,
        metrics: BSTextRenderContext = .default,
        truncationToken: NSAttributedString? = nil,
        previousSnapshot: BSLayoutSnapshot? = nil,
        editDelta: BSLayoutEditDelta? = nil
    ) -> BSLayoutResult {
        let startTime = CFAbsoluteTimeGetCurrent()
        let signpostID = BSRenderTelemetry.signposter.makeSignpostID()
        let state = BSRenderTelemetry.signposter.beginInterval("BSParagraphLayout", id: signpostID)
        defer {
            BSRenderTelemetry.signposter.endInterval("BSParagraphLayout", state)
        }

        let fullLength = text.length
        let resolvedRange: NSRange
        if let range = range,
           range.location != NSNotFound,
           range.location >= 0,
           range.length >= 0,
           range.location <= fullLength,
           range.length <= fullLength - range.location {
            resolvedRange = range
        } else {
            resolvedRange = NSRange(location: 0, length: fullLength)
        }

        let workingText: NSAttributedString
        if resolvedRange.location == 0 && resolvedRange.length == fullLength {
            workingText = (text.copy() as? NSAttributedString) ?? text
        } else {
            workingText = (text.attributedSubstring(from: resolvedRange).copy() as? NSAttributedString) ?? text.attributedSubstring(from: resolvedRange)
        }

        let (sanitizedText, attachmentEntries, drawFlags) = sanitizeForCoreText(workingText)
        let fallbackReason = determineFallbackReason(for: container)

        let paragraphs: [BSParagraphFragment]
        let dirtyCount: Int
        let reusedCount: Int

        if let reason = fallbackReason {
            BSRenderTelemetry.logFallback(reason, textLength: workingText.length)
            let whole = buildWholeContainerParagraph(
                sanitizedText: sanitizedText,
                container: container,
                metrics: metrics
            )
            paragraphs = whole.map { [$0] } ?? []
            dirtyCount = paragraphs.count
            reusedCount = 0
        } else {
            let built = buildIncrementalParagraphs(
                sanitizedText: sanitizedText,
                originalText: workingText,
                container: container,
                metrics: metrics,
                previousSnapshot: previousSnapshot,
                editDelta: editDelta
            )
            paragraphs = built.paragraphs
            dirtyCount = built.dirtyCount
            reusedCount = built.reusedCount
        }

        let finalized = finalizeSnapshot(
            paragraphs: paragraphs,
            sanitizedText: sanitizedText,
            originalText: workingText,
            attachmentEntries: attachmentEntries,
            drawFlags: drawFlags,
            container: container,
            metrics: metrics,
            truncationToken: truncationToken
        )

        let durationMs = max(0, (CFAbsoluteTimeGetCurrent() - startTime) * 1000.0)
        BSRenderTelemetry.emit(BSRenderTelemetrySample(
            dirtyParagraphCount: dirtyCount,
            totalParagraphCount: finalized.paragraphs.count,
            layoutDurationMs: durationMs,
            fallbackReason: fallbackReason,
            renderMode: .single,
            layoutCacheHitRate: BSLayoutCache.shared.hitRate
        ))

        return BSLayoutResult(
            snapshot: finalized,
            dirtyParagraphCount: dirtyCount,
            reusedParagraphCount: reusedCount,
            fallbackReason: fallbackReason
        )
    }

    public static func layout(
        document: BSTextDocument,
        container: BSContainerSpec,
        metrics: BSTextRenderContext = .default,
        previousSnapshot: BSLayoutSnapshot? = nil,
        editDelta: BSLayoutEditDelta? = nil
    ) -> BSLayoutResult {
        let attrText = buildCoreAttributedString(from: document, metrics: metrics)
        return layout(
            text: attrText,
            range: nil,
            container: container,
            metrics: metrics,
            truncationToken: nil,
            previousSnapshot: previousSnapshot,
            editDelta: editDelta
        )
    }

    // MARK: - CoreText Side-Table Sanitization

    private static func sanitizeForCoreText(
        _ source: NSAttributedString
    ) -> (NSAttributedString, [SanitizedAttachmentEntry], BSLayoutDrawFlags) {
        let mutable = NSMutableAttributedString(attributedString: source)
        let fullRange = NSRange(location: 0, length: mutable.length)
        var entries = [SanitizedAttachmentEntry]()
        var flags: BSLayoutDrawFlags = []

        if fullRange.length > 0 {
            flags.insert(.hasText)
        }

        let attachmentKey = NSAttributedString.Key(rawValue: TextAttribute.textAttachmentAttributeName)
        let attachmentSpecKey = NSAttributedString.Key(rawValue: "BSTextAttachmentSpec")
        let highlightKey = NSAttributedString.Key(rawValue: TextAttribute.textHighlightAttributeName)
        let highlightSpecKey = NSAttributedString.Key(rawValue: "BSTextHighlightSpec")
        let blockBorderKey = NSAttributedString.Key(rawValue: TextAttribute.textBlockBorderAttributeName)
        let bgBorderKey = NSAttributedString.Key(rawValue: TextAttribute.textBackgroundBorderAttributeName)
        let borderKey = NSAttributedString.Key(rawValue: TextAttribute.textBorderAttributeName)
        let shadowKey = NSAttributedString.Key(rawValue: TextAttribute.textShadowAttributeName)
        let innerShadowKey = NSAttributedString.Key(rawValue: TextAttribute.textInnerShadowAttributeName)
        let underlineKey = NSAttributedString.Key(rawValue: TextAttribute.textUnderlineAttributeName)
        let strikeKey = NSAttributedString.Key(rawValue: TextAttribute.textStrikethroughAttributeName)

        var attachmentReplacements: [(NSRange, Int)] = []

        mutable.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
            if attrs[highlightKey] != nil || attrs[highlightSpecKey] != nil {
                flags.insert(.hasHighlight)
            }
            if attrs[blockBorderKey] != nil {
                flags.insert(.hasBlockBorder)
            }
            if attrs[bgBorderKey] != nil {
                flags.insert(.hasBackgroundBorder)
            }
            if attrs[shadowKey] != nil || attrs[NSAttributedString.Key(rawValue: "NSShadow")] != nil {
                flags.insert(.hasShadow)
            }
            if attrs[underlineKey] != nil {
                flags.insert(.hasUnderline)
            }
            if attrs[innerShadowKey] != nil {
                flags.insert(.hasInnerShadow)
            }
            if attrs[strikeKey] != nil {
                flags.insert(.hasStrikethrough)
            }
            if attrs[borderKey] != nil {
                flags.insert(.hasBorder)
            }
            let spec = attrs[attachmentSpecKey] as? BSAttachmentSpec
            if attrs[attachmentKey] != nil || spec != nil {
                flags.insert(.hasAttachment)
                let idx = entries.count
                entries.append(SanitizedAttachmentEntry(index: idx, id: spec?.id, spec: spec))
                attachmentReplacements.append((range, idx))
            }
        }

        for key in strippedKeys {
            mutable.removeAttribute(key, range: fullRange)
        }
        for (range, idx) in attachmentReplacements {
            mutable.addAttribute(.bsAttachmentIndex, value: NSNumber(value: idx), range: range)
        }

        return ((mutable.copy() as? NSAttributedString) ?? mutable, entries, flags)
    }

    private static func determineFallbackReason(for container: BSContainerSpec) -> BSLayoutFallbackReason? {
        if !BSLayoutConfiguration.enableParagraphIncrementalLayout {
            return .incrementalDisabled
        }
        if container.path != nil {
            return .customPath
        }
        if !container.exclusionPaths.isEmpty {
            return .exclusionPaths
        }
        if container.isVerticalForm {
            return .verticalForm
        }
        if container.fixedLineHeight != nil {
            return .customLineModifier
        }
        return nil
    }

    // MARK: - Whole-Container Fallback Path

    private static func buildWholeContainerParagraph(
        sanitizedText: NSAttributedString,
        container: BSContainerSpec,
        metrics: BSTextRenderContext
    ) -> BSParagraphFragment? {
        guard sanitizedText.length > 0 else { return nil }
        let usableWidth = max(1, container.size.width - container.insets.left - container.insets.right)
        let usableHeight = max(1, container.size.height - container.insets.top - container.insets.bottom)
        let frameHeight = min(usableHeight, BSContainerSpec.maxSize.height)

        let path: CGPath
        if let customPath = container.path {
            path = customPath
        } else {
            let rect = CGRect(x: 0, y: 0, width: usableWidth, height: frameHeight)
            path = CGPath(rect: rect, transform: nil)
        }

        var frameAttrs: [CFString: Any] = [:]
        if container.isVerticalForm {
            frameAttrs[kCTFrameProgressionAttributeName] = CTFrameProgression.rightToLeft.rawValue
        }
        if !container.exclusionPaths.isEmpty {
            let paths = container.exclusionPaths.map { p -> [CFString: Any] in
                [kCTFramePathClippingPathAttributeName: p]
            }
            frameAttrs[kCTFrameClippingPathsAttributeName] = paths as CFArray
        }

        let setter = CTFramesetterCreateWithAttributedString(sanitizedText as CFAttributedString)
        let ctFrame = CTFramesetterCreateFrame(setter, CFRangeMake(0, sanitizedText.length), path, frameAttrs as CFDictionary)
        let cfLines = CTFrameGetLines(ctFrame)
        let lineCount = CFArrayGetCount(cfLines)
        guard lineCount > 0 else { return nil }

        var ctOrigins = [CGPoint](repeating: .zero, count: lineCount)
        CTFrameGetLineOrigins(ctFrame, CFRangeMake(0, lineCount), &ctOrigins)

        let baseOriginY = frameHeight - ctOrigins[0].y
        var fragments = [BSLineFragment]()
        fragments.reserveCapacity(lineCount)
        var maxBottom: CGFloat = 0

        for i in 0..<lineCount {
            let ctLine = Unmanaged<CTLine>.fromOpaque(CFArrayGetValueAtIndex(cfLines, i)).takeUnretainedValue()
            let localBaseline = CGPoint(x: ctOrigins[i].x, y: ctOrigins[0].y - ctOrigins[i].y)
            let frag = makeLineFragment(
                ctLine: ctLine,
                localLineIndex: i,
                localRowIndex: i,
                localBaselinePosition: localBaseline,
                isVertical: container.isVerticalForm
            )
            fragments.append(frag)
            maxBottom = max(maxBottom, frag.localBounds.maxY)
        }

        let firstTop = fragments.first?.localBounds.minY ?? 0
        return BSParagraphFragment(
            paragraphIndex: 0,
            stringRange: BSTextUTF16Range(location: 0, length: sanitizedText.length),
            originY: baseOriginY,
            height: max(0, maxBottom - firstTop),
            startLineIndex: 0,
            startRowIndex: 0,
            contentFingerprint: fingerprint(of: sanitizedText, range: NSRange(location: 0, length: sanitizedText.length)),
            isWholeContainerFallback: true,
            lines: fragments
        )
    }

    // MARK: - Incremental Paragraph-Fragment Engine (0.0000pt precision)

    private static func buildIncrementalParagraphs(
        sanitizedText: NSAttributedString,
        originalText: NSAttributedString,
        container: BSContainerSpec,
        metrics: BSTextRenderContext,
        previousSnapshot: BSLayoutSnapshot?,
        editDelta: BSLayoutEditDelta?
    ) -> (paragraphs: [BSParagraphFragment], dirtyCount: Int, reusedCount: Int) {
        let fullLength = sanitizedText.length
        guard fullLength > 0 else {
            return ([], 0, 0)
        }
        let ranges = splitParagraphRanges(in: sanitizedText.string)
        let usableWidth = max(1, container.size.width - container.insets.left - container.insets.right)

        // Determine reusable prefix/suffix ranges when previous snapshot & editDelta match.
        var reusablePrefixCount = 0
        var reusableSuffixCount = 0

        if let prev = previousSnapshot,
           let delta = editDelta,
           !prev.paragraphs.isEmpty,
           !prev.paragraphs[0].isWholeContainerFallback,
           prev.container == container,
           prev.metrics.layoutMetricsKey == metrics.layoutMetricsKey {

            let oldParagraphs = prev.paragraphs
            let editStart = max(0, delta.editedRangeBefore.location)
            let editOldEnd = max(editStart, delta.editedRangeBefore.location + delta.editedRangeBefore.length)
            let lengthDelta = delta.replacementLength - delta.editedRangeBefore.length
            let editNewEnd = max(editStart, editStart + delta.replacementLength)

            // Find dirty old range [oldStart...oldEnd].
            var oldStart = 0
            while oldStart < oldParagraphs.count {
                let pr = oldParagraphs[oldStart].stringRange
                if pr.location + pr.length > editStart {
                    break
                }
                oldStart += 1
            }
            if oldStart == oldParagraphs.count && oldParagraphs.count > 0 {
                oldStart = oldParagraphs.count - 1
            }

            var oldEnd = oldStart
            while oldEnd + 1 < oldParagraphs.count {
                let pr = oldParagraphs[oldEnd].stringRange
                if pr.location + pr.length >= editOldEnd {
                    break
                }
                oldEnd += 1
            }

            // Expand outward for adjacent paragraphs sharing TextBlockBorder.
            while oldStart > 0 && oldStart < ranges.count && hasBlockBorder(in: originalText, paragraphRange: ranges[oldStart]) {
                oldStart -= 1
            }

            // Match unaffected prefix paragraphs.
            while reusablePrefixCount < oldStart && reusablePrefixCount < ranges.count {
                let newR = ranges[reusablePrefixCount]
                let oldP = oldParagraphs[reusablePrefixCount]
                if oldP.stringRange.location == newR.location &&
                    oldP.stringRange.length == newR.length &&
                    oldP.contentFingerprint == fingerprint(of: sanitizedText, range: newR) {
                    reusablePrefixCount += 1
                } else {
                    break
                }
            }

            // Match unaffected suffix paragraphs.
            var oldTail = oldParagraphs.count - 1
            var newTail = ranges.count - 1
            while oldTail > oldEnd && newTail >= reusablePrefixCount {
                let oldP = oldParagraphs[oldTail]
                let newR = ranges[newTail]
                if newR.location >= editNewEnd &&
                    oldP.stringRange.location + lengthDelta == newR.location &&
                    oldP.stringRange.length == newR.length &&
                    oldP.contentFingerprint == fingerprint(of: sanitizedText, range: newR) {
                    reusableSuffixCount += 1
                    oldTail -= 1
                    newTail -= 1
                } else {
                    break
                }
            }
            // Also ensure adjacent TextBlockBorder paragraph immediately after dirty block is not split.
            while reusableSuffixCount > 0 {
                let candidateNewIdx = ranges.count - reusableSuffixCount
                if candidateNewIdx > 0 && hasBlockBorder(in: originalText, paragraphRange: ranges[candidateNewIdx - 1]) &&
                    hasBlockBorder(in: originalText, paragraphRange: ranges[candidateNewIdx]) {
                    reusableSuffixCount -= 1
                } else {
                    break
                }
            }
        }

        let newDirtyEnd = ranges.count - reusableSuffixCount
        var result = [BSParagraphFragment]()
        result.reserveCapacity(ranges.count)

        var runningLineIndex = 0
        var runningRowIndex = 0
        var dirtyCount = 0
        var reusedCount = 0

        // 1. Copy unaffected prefix paragraphs as-is (sharing LineBuffer).
        if let prev = previousSnapshot, reusablePrefixCount > 0 {
            for i in 0..<reusablePrefixCount {
                let p = prev.paragraphs[i]
                result.append(p)
                runningLineIndex = p.startLineIndex + p.lines.count
                runningRowIndex = p.startRowIndex + p.lines.count
                reusedCount += 1
            }
        }

        // 2. Typeset dirty middle paragraphs using sentinel "A" and exact bridgeBaselineDelta.
        for i in reusablePrefixCount..<newDirtyEnd {
            let pRange = ranges[i]
            let prevParagraph = result.last
            let built = typesetSingleParagraph(
                paragraphIndex: i,
                pRange: pRange,
                fullText: sanitizedText,
                usableWidth: usableWidth,
                previousParagraph: prevParagraph,
                startLineIndex: runningLineIndex,
                startRowIndex: runningRowIndex
            )
            result.append(built)
            runningLineIndex = built.startLineIndex + built.lines.count
            runningRowIndex = built.startRowIndex + built.lines.count
            dirtyCount += 1
        }

        // 3. O(1) shift unaffected suffix paragraphs after measuring boundary bridgeBaselineDelta once.
        if let prev = previousSnapshot, reusableSuffixCount > 0 {
            let oldSuffixStart = prev.paragraphs.count - reusableSuffixCount
            let firstOldSuffix = prev.paragraphs[oldSuffixStart]
            let firstNewSuffixRange = ranges[newDirtyEnd]
            let targetOriginY: CGFloat
            if let lastBuilt = result.last,
               let prevLastLine = lastBuilt.lines.last,
               let nextFirstLine = firstOldSuffix.lines.first {
                let deltaY = bridgeBaselineDelta(
                    fullText: sanitizedText,
                    prevLastGlobalRange: lastBuilt.globalStringRange(for: prevLastLine),
                    nextFirstGlobalRange: NSRange(location: firstNewSuffixRange.location + nextFirstLine.localStringRange.location, length: nextFirstLine.localStringRange.length),
                    usableWidth: usableWidth,
                    fallbackDelta: prevLastLine.descent + prevLastLine.leading + nextFirstLine.ascent
                )
                targetOriginY = lastBuilt.originY + prevLastLine.localBaselinePosition.y + deltaY
            } else {
                targetOriginY = firstOldSuffix.originY
            }
            let originYDelta = targetOriginY - firstOldSuffix.originY
            let stringLocDelta = firstNewSuffixRange.location - firstOldSuffix.stringRange.location
            let lineIdxDelta = runningLineIndex - firstOldSuffix.startLineIndex
            let rowIdxDelta = runningRowIndex - firstOldSuffix.startRowIndex

            for offset in 0..<reusableSuffixCount {
                let oldP = prev.paragraphs[oldSuffixStart + offset]
                let newP = oldP.shifted(
                    paragraphIndex: newDirtyEnd + offset,
                    stringLocationDelta: stringLocDelta,
                    originYDelta: originYDelta,
                    lineIndexDelta: lineIdxDelta,
                    rowIndexDelta: rowIdxDelta
                )
                result.append(newP)
                reusedCount += 1
            }
        }

        return (result, dirtyCount, reusedCount)
    }

    private static func typesetSingleParagraph(
        paragraphIndex: Int,
        pRange: NSRange,
        fullText: NSAttributedString,
        usableWidth: CGFloat,
        previousParagraph: BSParagraphFragment?,
        startLineIndex: Int,
        startRowIndex: Int
    ) -> BSParagraphFragment {
        let frameHeight = BSContainerSpec.maxSize.height
        let sub = fullText.attributedSubstring(from: pRange)
        let typesetSource: NSAttributedString
        if pRange.location + pRange.length < fullText.length && sub.length > 0 {
            let mutable = NSMutableAttributedString(attributedString: sub)
            mutable.append(makeSentinel(inheritingFrom: sub))
            typesetSource = mutable
        } else {
            typesetSource = sub
        }

        let rectPath = CGPath(rect: CGRect(x: 0, y: 0, width: usableWidth, height: frameHeight), transform: nil)
        let setter = CTFramesetterCreateWithAttributedString(typesetSource as CFAttributedString)
        let ctFrame = CTFramesetterCreateFrame(setter, CFRangeMake(0, pRange.length), rectPath, nil)
        let cfLines = CTFrameGetLines(ctFrame)
        let lineCount = CFArrayGetCount(cfLines)

        var ctOrigins = [CGPoint](repeating: .zero, count: max(1, lineCount))
        if lineCount > 0 {
            CTFrameGetLineOrigins(ctFrame, CFRangeMake(0, lineCount), &ctOrigins)
        }

        var lines = [BSLineFragment]()
        lines.reserveCapacity(lineCount)
        var maxBottom: CGFloat = 0

        for i in 0..<lineCount {
            let ctLine = Unmanaged<CTLine>.fromOpaque(CFArrayGetValueAtIndex(cfLines, i)).takeUnretainedValue()
            let baseline = CGPoint(x: ctOrigins[i].x, y: ctOrigins[0].y - ctOrigins[i].y)
            let frag = makeLineFragment(
                ctLine: ctLine,
                localLineIndex: i,
                localRowIndex: i,
                localBaselinePosition: baseline,
                isVertical: false
            )
            lines.append(frag)
            maxBottom = max(maxBottom, frag.localBounds.maxY)
        }

        let originY: CGFloat
        if let prevP = previousParagraph,
           let prevLast = prevP.lines.last,
           let thisFirst = lines.first {
            let deltaY = bridgeBaselineDelta(
                fullText: fullText,
                prevLastGlobalRange: prevP.globalStringRange(for: prevLast),
                nextFirstGlobalRange: NSRange(location: pRange.location + thisFirst.localStringRange.location, length: thisFirst.localStringRange.length),
                usableWidth: usableWidth,
                fallbackDelta: prevLast.descent + prevLast.leading + thisFirst.ascent
            )
            originY = prevP.originY + prevLast.localBaselinePosition.y + deltaY
        } else if lineCount > 0 {
            originY = frameHeight - ctOrigins[0].y
        } else {
            originY = 0
        }

        let firstTop = lines.first?.localBounds.minY ?? 0
        return BSParagraphFragment(
            paragraphIndex: paragraphIndex,
            stringRange: BSTextUTF16Range(pRange),
            originY: originY,
            height: max(0, maxBottom - firstTop),
            startLineIndex: startLineIndex,
            startRowIndex: startRowIndex,
            contentFingerprint: fingerprint(of: fullText, range: pRange),
            isWholeContainerFallback: false,
            lines: lines
        )
    }

    /// Measures exact CoreText baseline delta between the last line of paragraph `p` and first line of `p+1`.
    private static func bridgeBaselineDelta(
        fullText: NSAttributedString,
        prevLastGlobalRange: NSRange,
        nextFirstGlobalRange: NSRange,
        usableWidth: CGFloat,
        fallbackDelta: CGFloat
    ) -> CGFloat {
        guard prevLastGlobalRange.length > 0,
              nextFirstGlobalRange.length > 0,
              prevLastGlobalRange.location >= 0,
              nextFirstGlobalRange.location >= 0,
              prevLastGlobalRange.location + prevLastGlobalRange.length <= fullText.length,
              nextFirstGlobalRange.location + nextFirstGlobalRange.length <= fullText.length else {
            return fallbackDelta
        }

        let combined = NSMutableAttributedString(attributedString: fullText.attributedSubstring(from: prevLastGlobalRange))
        combined.append(fullText.attributedSubstring(from: nextFirstGlobalRange))
        let pairLength = combined.length
        if nextFirstGlobalRange.location + nextFirstGlobalRange.length < fullText.length && combined.length > 0 {
            combined.append(makeSentinel(inheritingFrom: combined))
        }

        let frameHeight = BSContainerSpec.maxSize.height
        let rectPath = CGPath(rect: CGRect(x: 0, y: 0, width: usableWidth, height: frameHeight), transform: nil)
        let setter = CTFramesetterCreateWithAttributedString(combined as CFAttributedString)
        let ctFrame = CTFramesetterCreateFrame(setter, CFRangeMake(0, pairLength), rectPath, nil)
        let cfLines = CTFrameGetLines(ctFrame)
        guard CFArrayGetCount(cfLines) >= 2 else {
            return fallbackDelta
        }
        var origins = [CGPoint](repeating: .zero, count: 2)
        CTFrameGetLineOrigins(ctFrame, CFRangeMake(0, 2), &origins)
        let delta = origins[0].y - origins[1].y
        return delta.isFinite ? delta : fallbackDelta
    }

    private static func makeSentinel(inheritingFrom source: NSAttributedString) -> NSAttributedString {
        let lastIndex = max(0, source.length - 1)
        var attrs = source.attributes(at: lastIndex, effectiveRange: nil)
        for key in discontinuousKeysForSentinel {
            attrs.removeValue(forKey: key)
        }
        return NSAttributedString(string: "A", attributes: attrs)
    }

    // MARK: - Finalization, Truncation & Side Tables

    private static func finalizeSnapshot(
        paragraphs: [BSParagraphFragment],
        sanitizedText: NSAttributedString,
        originalText: NSAttributedString,
        attachmentEntries: [SanitizedAttachmentEntry],
        drawFlags: BSLayoutDrawFlags,
        container: BSContainerSpec,
        metrics: BSTextRenderContext,
        truncationToken: NSAttributedString?
    ) -> BSLayoutSnapshot {
        var visibleParagraphs = paragraphs
        var totalLines = paragraphs.reduce(0) { $0 + $1.lines.count }
        var totalRows = paragraphs.last.map { $0.startRowIndex + $0.lines.count } ?? 0
        var needTruncation = false
        var truncatedLine: BSLineFragment?
        var truncatedOffset = CGPoint.zero

        // Handle maximumNumberOfRows truncation with single ellipsis guarantee.
        if container.maximumNumberOfRows > 0 && totalLines > container.maximumNumberOfRows {
            needTruncation = true
            let maxLines = container.maximumNumberOfRows
            var trimmed = [BSParagraphFragment]()
            var remaining = maxLines
            for p in paragraphs {
                if remaining <= 0 { break }
                if p.lines.count <= remaining {
                    trimmed.append(p)
                    remaining -= p.lines.count
                } else {
                    let slicedLines = Array(p.lines.prefix(remaining))
                    let lastTop = slicedLines.first?.localBounds.minY ?? 0
                    let lastBottom = slicedLines.map(\.localBounds.maxY).max() ?? lastTop
                    let slicedRange = slicedLines.last.map {
                        BSTextUTF16Range(
                            location: p.stringRange.location,
                            length: max(0, ($0.localStringRange.location + $0.localStringRange.length))
                        )
                    } ?? p.stringRange
                    trimmed.append(BSParagraphFragment(
                        paragraphIndex: p.paragraphIndex,
                        stringRange: slicedRange,
                        originY: p.originY,
                        height: max(0, lastBottom - lastTop),
                        startLineIndex: p.startLineIndex,
                        startRowIndex: p.startRowIndex,
                        contentFingerprint: p.contentFingerprint,
                        isWholeContainerFallback: p.isWholeContainerFallback,
                        lines: slicedLines
                    ))
                    remaining = 0
                }
            }
            visibleParagraphs = trimmed
            totalLines = maxLines
            totalRows = maxLines

            if container.truncationType != .none,
               let lastP = visibleParagraphs.last,
               let lastLine = lastP.lines.last {
                let usableWidth = max(1, container.size.width - container.insets.left - container.insets.right)
                let globalLineRange = lastP.globalStringRange(for: lastLine)
                if globalLineRange.location >= 0 && globalLineRange.location + globalLineRange.length <= sanitizedText.length {
                    let rawLineText = NSMutableAttributedString(attributedString: sanitizedText.attributedSubstring(from: globalLineRange))
                    // Strip trailing newline characters so CoreText does not place the ellipsis on a blank tail.
                    while rawLineText.length > 0 {
                        let lastChar = (rawLineText.string as NSString).character(at: rawLineText.length - 1)
                        if BSTextCoreUtilities.isLinebreakChar(lastChar) {
                            rawLineText.deleteCharacters(in: NSRange(location: rawLineText.length - 1, length: 1))
                        } else {
                            break
                        }
                    }

                    let tokenAttr: NSAttributedString
                    if let provided = truncationToken, provided.length > 0 {
                        tokenAttr = sanitizeForCoreText(provided).0
                    } else {
                        let sampleAttrs = rawLineText.length > 0 ? rawLineText.attributes(at: rawLineText.length - 1, effectiveRange: nil) : [:]
                        tokenAttr = NSAttributedString(string: TextAttribute.textTruncationToken, attributes: sampleAttrs)
                    }
                    let tokenCTLine = CTLineCreateWithAttributedString(tokenAttr as CFAttributedString)
                    let ctTruncType: CTLineTruncationType
                    switch container.truncationType {
                    case .start:
                        rawLineText.insert(tokenAttr, at: 0)
                        ctTruncType = .start
                    case .middle:
                        let nsRaw = rawLineText.string as NSString
                        let mid = nsRaw.length / 2
                        let cluster = nsRaw.rangeOfComposedCharacterSequence(at: min(mid, max(0, nsRaw.length - 1)))
                        rawLineText.insert(tokenAttr, at: cluster.location)
                        ctTruncType = .middle
                    case .end, .none:
                        rawLineText.append(tokenAttr)
                        ctTruncType = .end
                    }

                    let fullCandidateLine = CTLineCreateWithAttributedString(rawLineText as CFAttributedString)
                    let truncatedCTLine = CTLineCreateTruncatedLine(fullCandidateLine, usableWidth, ctTruncType, tokenCTLine) ?? fullCandidateLine
                    truncatedLine = makeLineFragment(
                        ctLine: truncatedCTLine,
                        localLineIndex: lastLine.localLineIndex,
                        localRowIndex: lastLine.localRowIndex,
                        localBaselinePosition: lastLine.localBaselinePosition,
                        isVertical: lastLine.isVertical
                    )
                    truncatedOffset = CGPoint(x: container.insets.left, y: container.insets.top + lastP.originY)
                }
            }
        }

        // Compute bounding rect using hasBoundingRect guard (never union with CGRect.zero).
        var hasBoundingRect = false
        var boundingRect = CGRect.zero
        for p in visibleParagraphs {
            for line in p.lines {
                let globalRect = p.globalBounds(for: line, insets: container.insets)
                if !hasBoundingRect {
                    boundingRect = globalRect
                    hasBoundingRect = true
                } else {
                    boundingRect = boundingRect.union(globalRect)
                }
            }
        }
        if let trunc = truncatedLine {
            let truncRect = trunc.localBounds.offsetBy(dx: truncatedOffset.x, dy: truncatedOffset.y)
            if !hasBoundingRect {
                boundingRect = truncRect
                hasBoundingRect = true
            } else {
                boundingRect = boundingRect.union(truncRect)
            }
        }

        let boundingSize = hasBoundingRect
            ? metrics.pixelCeil(CGSize(
                width: max(0, boundingRect.maxX + container.insets.right),
                height: max(0, boundingRect.maxY + container.insets.bottom)
            ))
            : .zero

        let visibleLength: Int
        if let lastP = visibleParagraphs.last {
            visibleLength = min(originalText.length, lastP.stringRange.location + lastP.stringRange.length)
        } else {
            visibleLength = 0
        }
        let visibleRange = BSTextUTF16Range(location: 0, length: visibleLength)

        // Build attachment placements from side table.
        var placements = [BSAttachmentPlacement]()
        if !attachmentEntries.isEmpty {
            let entryByIndex = Dictionary(uniqueKeysWithValues: attachmentEntries.map { ($0.index, $0) })
            for p in visibleParagraphs {
                let ctBase = p.ctStringOffset()
                for line in p.lines {
                    let origin = p.globalBaselinePosition(for: line, insets: container.insets)
                    for run in line.runMetrics {
                        guard let attIdx = run.attachmentIndex,
                              let entry = entryByIndex[attIdx] else { continue }
                        let rect = CGRect(
                            x: origin.x + run.typographicBounds.origin.x,
                            y: origin.y - run.ascent,
                            width: run.width,
                            height: run.ascent + run.descent
                        )
                        let globalR = BSTextUTF16Range(
                            location: ctBase + run.localStringRange.location,
                            length: run.localStringRange.length
                        )
                        placements.append(BSAttachmentPlacement(
                            id: entry.id,
                            attachmentIndex: attIdx,
                            stringRange: globalR,
                            rect: rect,
                            spec: entry.spec
                        ))
                    }
                }
            }
        }

        let byteCost = 512 + visibleParagraphs.count * 128 + totalLines * 256 + placements.count * 96
        let draft = BSLayoutSnapshot(
            id: nextSnapshotID(),
            container: container,
            metrics: metrics,
            textLength: originalText.length,
            paragraphs: visibleParagraphs,
            textBoundingRect: boundingRect,
            textBoundingSize: boundingSize,
            visibleRange: visibleRange,
            lineCount: totalLines,
            rowCount: totalRows,
            needTruncation: needTruncation,
            truncatedLine: truncatedLine,
            truncatedLineParagraphOffset: truncatedOffset,
            drawFlags: drawFlags,
            attachments: placements,
            highlights: [],
            estimatedByteCost: byteCost
        )

        // Build highlight regions using draft's BiDi-aware selectionRects.
        var highlightRegions = [BSHighlightRegion]()
        if drawFlags.contains(.hasHighlight) && visibleLength > 0 {
            let hlSpecKey = NSAttributedString.Key(rawValue: "BSTextHighlightSpec")
            let hlLegacyKey = NSAttributedString.Key(rawValue: TextAttribute.textHighlightAttributeName)
            let visNSRange = visibleRange.nsRange
            originalText.enumerateAttributes(in: visNSRange, options: []) { attrs, range, _ in
                if let spec = attrs[hlSpecKey] as? BSHighlightSpec {
                    let rects = draft.selectionRects(for: range, inPlainText: originalText.string)
                    highlightRegions.append(BSHighlightRegion(
                        stringRange: BSTextUTF16Range(range),
                        spec: spec,
                        visualRects: rects
                    ))
                } else if attrs[hlLegacyKey] != nil {
                    let rects = draft.selectionRects(for: range, inPlainText: originalText.string)
                    highlightRegions.append(BSHighlightRegion(
                        stringRange: BSTextUTF16Range(range),
                        spec: nil,
                        visualRects: rects
                    ))
                }
            }
        }

        return BSLayoutSnapshot(
            id: draft.id,
            container: draft.container,
            metrics: draft.metrics,
            textLength: draft.textLength,
            paragraphs: draft.paragraphs,
            textBoundingRect: draft.textBoundingRect,
            textBoundingSize: draft.textBoundingSize,
            visibleRange: draft.visibleRange,
            lineCount: draft.lineCount,
            rowCount: draft.rowCount,
            needTruncation: draft.needTruncation,
            truncatedLine: draft.truncatedLine,
            truncatedLineParagraphOffset: draft.truncatedLineParagraphOffset,
            drawFlags: draft.drawFlags,
            attachments: draft.attachments,
            highlights: highlightRegions,
            estimatedByteCost: draft.estimatedByteCost + highlightRegions.count * 96
        )
    }

    // MARK: - Line Metrics Builder

    private static func makeLineFragment(
        ctLine: CTLine,
        localLineIndex: Int,
        localRowIndex: Int,
        localBaselinePosition: CGPoint,
        isVertical: Bool
    ) -> BSLineFragment {
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(ctLine, &ascent, &descent, &leading))
        let trailingWS = CGFloat(CTLineGetTrailingWhitespaceWidth(ctLine))
        let cfRange = CTLineGetStringRange(ctLine)
        let lineBounds = CGRect(
            x: localBaselinePosition.x,
            y: localBaselinePosition.y - ascent,
            width: max(0, width),
            height: max(0, ascent + descent)
        )

        let cfRuns = CTLineGetGlyphRuns(ctLine)
        let runCount = CFArrayGetCount(cfRuns)
        var runMetrics = [BSGlyphRunMetrics]()
        runMetrics.reserveCapacity(runCount)
        var firstGlyphPos: CGFloat = 0

        for r in 0..<runCount {
            let run = Unmanaged<CTRun>.fromOpaque(CFArrayGetValueAtIndex(cfRuns, r)).takeUnretainedValue()
            var rAscent: CGFloat = 0
            var rDescent: CGFloat = 0
            var rLeading: CGFloat = 0
            let rWidth = CGFloat(CTRunGetTypographicBounds(run, CFRangeMake(0, 0), &rAscent, &rDescent, &rLeading))
            let rRange = CTRunGetStringRange(run)
            let attrs = CTRunGetAttributes(run) as NSDictionary
            let attIdx = (attrs[NSAttributedString.Key.bsAttachmentIndex.rawValue] as? NSNumber)?.intValue
            let isRTL = CTRunGetStatus(run).contains(.rightToLeft)
            var rPos = CGPoint.zero
            if CTRunGetGlyphCount(run) > 0 {
                CTRunGetPositions(run, CFRangeMake(0, 1), &rPos)
                if r == 0 {
                    firstGlyphPos = isVertical ? rPos.y : rPos.x
                }
            }
            let rBounds = CGRect(x: rPos.x, y: -rAscent, width: max(0, rWidth), height: max(0, rAscent + rDescent))
            runMetrics.append(BSGlyphRunMetrics(
                runIndex: r,
                localStringRange: BSTextUTF16Range(location: rRange.location, length: rRange.length),
                typographicBounds: rBounds,
                ascent: rAscent,
                descent: rDescent,
                leading: rLeading,
                width: max(0, rWidth),
                attachmentIndex: attIdx,
                isRTL: isRTL
            ))
        }

        return BSLineFragment(
            localLineIndex: localLineIndex,
            localRowIndex: localRowIndex,
            localStringRange: BSTextUTF16Range(location: cfRange.location, length: cfRange.length),
            localBaselinePosition: localBaselinePosition,
            ascent: ascent,
            descent: descent,
            leading: leading,
            width: max(0, width),
            trailingWhitespaceWidth: trailingWS,
            firstGlyphPosition: firstGlyphPos,
            localBounds: lineBounds,
            isVertical: isVertical,
            runMetrics: runMetrics,
            ctLine: BSImmutableCTLine(ctLine)
        )
    }

    // MARK: - Paragraph Splitting & Fingerprinting

    /// Splits string into paragraph UTF-16 ranges on `\n`, `\r\n`, `\r`, `\u{2029}` (preserving `\u{2028}` inside the paragraph).
    private static func splitParagraphRanges(in string: String) -> [NSRange] {
        let nsStr = string as NSString
        let total = nsStr.length
        guard total > 0 else { return [] }
        var ranges = [NSRange]()
        var start = 0
        var idx = 0
        while idx < total {
            let ch = nsStr.character(at: idx)
            if ch == 0x000A || ch == 0x2029 { // LF or PS
                let end = idx + 1
                ranges.append(NSRange(location: start, length: end - start))
                start = end
                idx = end
            } else if ch == 0x000D { // CR or CRLF
                let end = (idx + 1 < total && nsStr.character(at: idx + 1) == 0x000A) ? (idx + 2) : (idx + 1)
                ranges.append(NSRange(location: start, length: end - start))
                start = end
                idx = end
            } else {
                idx += 1
            }
        }
        if start < total {
            ranges.append(NSRange(location: start, length: total - start))
        }
        return ranges
    }

    private static func hasBlockBorder(in text: NSAttributedString, paragraphRange: NSRange) -> Bool {
        guard paragraphRange.location >= 0,
              paragraphRange.length > 0,
              paragraphRange.location + paragraphRange.length <= text.length else {
            return false
        }
        var found = false
        let key = NSAttributedString.Key(rawValue: TextAttribute.textBlockBorderAttributeName)
        text.enumerateAttribute(key, in: paragraphRange, options: .longestEffectiveRangeNotRequired) { value, _, stop in
            if value != nil {
                found = true
                stop.pointee = true
            }
        }
        return found
    }

    private static func fingerprint(of text: NSAttributedString, range: NSRange) -> UInt64 {
        var hasher = Hasher()
        let nsStr = text.string as NSString
        hasher.combine(range.length)
        hasher.combine(nsStr.substring(with: range))
        text.enumerateAttributes(in: range, options: []) { attrs, subRange, _ in
            hasher.combine(subRange.location - range.location)
            hasher.combine(subRange.length)
            hasher.combine(attrs.count)
            for (k, v) in attrs.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                hasher.combine(k.rawValue)
                if let obj = v as? NSObject {
                    hasher.combine(obj.hash)
                }
            }
        }
        return UInt64(bitPattern: Int64(hasher.finalize()))
    }

    // MARK: - BSTextDocument Conversion

    private static func buildCoreAttributedString(
        from document: BSTextDocument,
        metrics: BSTextRenderContext
    ) -> NSAttributedString {
        let mutable = NSMutableAttributedString(string: document.plainText)
        let total = mutable.length
        for run in document.runs {
            let loc = run.range.location
            let len = run.range.length
            guard loc >= 0, len > 0, loc <= total, len <= total - loc else { continue }
            let range = NSRange(location: loc, length: len)
            let attrs = run.attributes
            if let fontSpec = attrs.font {
                mutable.addAttribute(NSAttributedString.Key(rawValue: "NSFont"), value: fontSpec.makeCTFont(), range: range)
            }
            if let fg = attrs.foregroundColor {
                mutable.addAttribute(NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String), value: fg.resolveCGColor(in: metrics), range: range)
            }
            if let kern = attrs.kern {
                mutable.addAttribute(NSAttributedString.Key(rawValue: "NSKern"), value: NSNumber(value: kern), range: range)
            }
            if let para = attrs.paragraphStyle {
                mutable.addAttribute(NSAttributedString.Key(rawValue: "NSParagraphStyle"), value: para.makeCTParagraphStyle(), range: range)
            }
            if let ruby = attrs.ruby, let ctRuby = ruby.makeCTRubyAnnotation() {
                mutable.addAttribute(NSAttributedString.Key(rawValue: kCTRubyAnnotationAttributeName as String), value: ctRuby, range: range)
            }
            if let backed = attrs.backedString {
                mutable.addAttribute(.bsBackedString, value: TextBackedString.stringWithString(backed), range: range)
            }
            if let binding = attrs.binding {
                mutable.addAttribute(.bsBinding, value: TextBinding.binding(with: binding.deleteConfirm), range: range)
            }
            if let attID = attrs.attachmentID, let spec = document.attachments[attID] {
                mutable.addAttribute(NSAttributedString.Key(rawValue: "BSTextAttachmentSpec"), value: spec, range: range)
            }
            if let hl = attrs.highlight {
                mutable.addAttribute(NSAttributedString.Key(rawValue: "BSTextHighlightSpec"), value: hl, range: range)
            }
        }
        return mutable
    }
}
