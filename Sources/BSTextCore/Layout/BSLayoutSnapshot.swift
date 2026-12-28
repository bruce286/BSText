//
//  BSLayoutSnapshot.swift
//  BSTextCore
//
//  Truly immutable, Sendable value-type layout snapshot with O(1) paragraph shifting.
//

import Foundation
import CoreText
import CoreGraphics

/// Bitmask summarizing which visual passes are needed when drawing a `BSLayoutSnapshot`.
public struct BSLayoutDrawFlags: OptionSet, Hashable, Sendable {
    public let rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }

    public static let hasText             = BSLayoutDrawFlags(rawValue: 1 << 0)
    public static let hasHighlight        = BSLayoutDrawFlags(rawValue: 1 << 1)
    public static let hasBlockBorder      = BSLayoutDrawFlags(rawValue: 1 << 2)
    public static let hasBackgroundBorder = BSLayoutDrawFlags(rawValue: 1 << 3)
    public static let hasShadow           = BSLayoutDrawFlags(rawValue: 1 << 4)
    public static let hasUnderline        = BSLayoutDrawFlags(rawValue: 1 << 5)
    public static let hasAttachment       = BSLayoutDrawFlags(rawValue: 1 << 6)
    public static let hasInnerShadow      = BSLayoutDrawFlags(rawValue: 1 << 7)
    public static let hasStrikethrough    = BSLayoutDrawFlags(rawValue: 1 << 8)
    public static let hasBorder           = BSLayoutDrawFlags(rawValue: 1 << 9)
}

/// Compact value-type metrics for a single `CTRun` relative to its owning paragraph.
public struct BSGlyphRunMetrics: Hashable, Sendable {
    public let runIndex: Int
    public let localStringRange: BSTextUTF16Range
    public let typographicBounds: CGRect
    public let ascent: CGFloat
    public let descent: CGFloat
    public let leading: CGFloat
    public let width: CGFloat
    public let attachmentIndex: Int?
    public let isRTL: Bool

    public init(
        runIndex: Int,
        localStringRange: BSTextUTF16Range,
        typographicBounds: CGRect,
        ascent: CGFloat,
        descent: CGFloat,
        leading: CGFloat,
        width: CGFloat,
        attachmentIndex: Int?,
        isRTL: Bool
    ) {
        self.runIndex = runIndex
        self.localStringRange = localStringRange
        self.typographicBounds = typographicBounds
        self.ascent = ascent
        self.descent = descent
        self.leading = leading
        self.width = width
        self.attachmentIndex = attachmentIndex
        self.isRTL = isRTL
    }
}

/// Immutable value-type line fragment relative to its owning paragraph origin.
public struct BSLineFragment: Sendable {
    public let localLineIndex: Int
    public let localRowIndex: Int
    public let localStringRange: BSTextUTF16Range
    public let localBaselinePosition: CGPoint
    public let ascent: CGFloat
    public let descent: CGFloat
    public let leading: CGFloat
    public let width: CGFloat
    public let trailingWhitespaceWidth: CGFloat
    public let firstGlyphPosition: CGFloat
    public let localBounds: CGRect
    public let isVertical: Bool
    public let runMetrics: [BSGlyphRunMetrics]
    public let ctLine: BSImmutableCTLine

    public init(
        localLineIndex: Int,
        localRowIndex: Int,
        localStringRange: BSTextUTF16Range,
        localBaselinePosition: CGPoint,
        ascent: CGFloat,
        descent: CGFloat,
        leading: CGFloat,
        width: CGFloat,
        trailingWhitespaceWidth: CGFloat,
        firstGlyphPosition: CGFloat,
        localBounds: CGRect,
        isVertical: Bool,
        runMetrics: [BSGlyphRunMetrics],
        ctLine: BSImmutableCTLine
    ) {
        self.localLineIndex = localLineIndex
        self.localRowIndex = localRowIndex
        self.localStringRange = localStringRange
        self.localBaselinePosition = localBaselinePosition
        self.ascent = ascent
        self.descent = descent
        self.leading = leading
        self.width = width
        self.trailingWhitespaceWidth = trailingWhitespaceWidth
        self.firstGlyphPosition = firstGlyphPosition
        self.localBounds = localBounds
        self.isVertical = isVertical
        self.runMetrics = runMetrics
        self.ctLine = ctLine
    }
}

/// Immutable paragraph fragment sharing its immutable `LineBuffer` across O(1) vertical shifts.
public struct BSParagraphFragment: Sendable {
    private final class LineBuffer: Sendable {
        let elements: [BSLineFragment]
        init(_ elements: [BSLineFragment]) {
            self.elements = elements
        }
    }

    public let paragraphIndex: Int
    public let stringRange: BSTextUTF16Range
    public let originY: CGFloat
    public let height: CGFloat
    public let startLineIndex: Int
    public let startRowIndex: Int
    public let contentFingerprint: UInt64
    public let isWholeContainerFallback: Bool
    private let lineBuffer: LineBuffer

    public var lines: [BSLineFragment] {
        return lineBuffer.elements
    }

    public var linesStorageIdentity: ObjectIdentifier {
        return ObjectIdentifier(lineBuffer)
    }

    public init(
        paragraphIndex: Int,
        stringRange: BSTextUTF16Range,
        originY: CGFloat,
        height: CGFloat,
        startLineIndex: Int,
        startRowIndex: Int,
        contentFingerprint: UInt64,
        isWholeContainerFallback: Bool,
        lines: [BSLineFragment]
    ) {
        self.paragraphIndex = paragraphIndex
        self.stringRange = stringRange
        self.originY = originY
        self.height = height
        self.startLineIndex = startLineIndex
        self.startRowIndex = startRowIndex
        self.contentFingerprint = contentFingerprint
        self.isWholeContainerFallback = isWholeContainerFallback
        self.lineBuffer = LineBuffer(lines)
    }

    private init(
        paragraphIndex: Int,
        stringRange: BSTextUTF16Range,
        originY: CGFloat,
        height: CGFloat,
        startLineIndex: Int,
        startRowIndex: Int,
        contentFingerprint: UInt64,
        isWholeContainerFallback: Bool,
        lineBuffer: LineBuffer
    ) {
        self.paragraphIndex = paragraphIndex
        self.stringRange = stringRange
        self.originY = originY
        self.height = height
        self.startLineIndex = startLineIndex
        self.startRowIndex = startRowIndex
        self.contentFingerprint = contentFingerprint
        self.isWholeContainerFallback = isWholeContainerFallback
        self.lineBuffer = lineBuffer
    }

    /// Global UTF-16 offset corresponding to index 0 inside each `CTLine` of this paragraph.
    public func ctStringOffset() -> Int {
        return isWholeContainerFallback ? 0 : stringRange.location
    }

    public func globalStringRange(for line: BSLineFragment) -> NSRange {
        let base = ctStringOffset()
        return NSRange(location: base + line.localStringRange.location, length: line.localStringRange.length)
    }

    public func globalBaselinePosition(for line: BSLineFragment, insets: BSTextEdgeInsets) -> CGPoint {
        return CGPoint(
            x: insets.left + line.localBaselinePosition.x,
            y: insets.top + originY + line.localBaselinePosition.y
        )
    }

    public func globalBounds(for line: BSLineFragment, insets: BSTextEdgeInsets) -> CGRect {
        return CGRect(
            x: insets.left + line.localBounds.origin.x,
            y: insets.top + originY + line.localBounds.origin.y,
            width: line.localBounds.size.width,
            height: line.localBounds.size.height
        )
    }

    /// O(1) vertical and index shift sharing the exact same immutable `LineBuffer`.
    public func shifted(
        paragraphIndex: Int,
        stringLocationDelta: Int,
        originYDelta: CGFloat,
        lineIndexDelta: Int,
        rowIndexDelta: Int
    ) -> BSParagraphFragment {
        return BSParagraphFragment(
            paragraphIndex: paragraphIndex,
            stringRange: BSTextUTF16Range(location: stringRange.location + stringLocationDelta, length: stringRange.length),
            originY: originY + originYDelta,
            height: height,
            startLineIndex: startLineIndex + lineIndexDelta,
            startRowIndex: startRowIndex + rowIndexDelta,
            contentFingerprint: contentFingerprint,
            isWholeContainerFallback: isWholeContainerFallback,
            lineBuffer: lineBuffer
        )
    }
}

/// Side-table placement for an inline attachment computed during layout.
public struct BSAttachmentPlacement: Hashable, Sendable {
    public let id: BSAttachmentID?
    public let attachmentIndex: Int
    public let stringRange: BSTextUTF16Range
    public let rect: CGRect
    public let spec: BSAttachmentSpec?

    public init(
        id: BSAttachmentID?,
        attachmentIndex: Int,
        stringRange: BSTextUTF16Range,
        rect: CGRect,
        spec: BSAttachmentSpec?
    ) {
        self.id = id
        self.attachmentIndex = attachmentIndex
        self.stringRange = stringRange
        self.rect = rect
        self.spec = spec
    }
}

/// Side-table hit region for an interactive highlight range computed during layout.
public struct BSHighlightRegion: Hashable, Sendable {
    public let stringRange: BSTextUTF16Range
    public let spec: BSHighlightSpec?
    public let visualRects: [CGRect]

    public init(
        stringRange: BSTextUTF16Range,
        spec: BSHighlightSpec?,
        visualRects: [CGRect]
    ) {
        self.stringRange = stringRange
        self.spec = spec
        self.visualRects = visualRects
    }
}

/// Describes a text replacement edit in UTF-16 coordinates prior to incremental relayout.
public struct BSLayoutEditDelta: Hashable, Sendable {
    public var editedRangeBefore: BSTextUTF16Range
    public var replacementLength: Int

    public init(editedRangeBefore: BSTextUTF16Range, replacementLength: Int) {
        self.editedRangeBefore = editedRangeBefore
        self.replacementLength = max(0, replacementLength)
    }

    public init(editedRangeBefore: NSRange, replacementLength: Int) {
        self.editedRangeBefore = BSTextUTF16Range(editedRangeBefore)
        self.replacementLength = max(0, replacementLength)
    }

    /// Merges two sequential edit deltas into one conservative bounding delta.
    public func merged(with next: BSLayoutEditDelta) -> BSLayoutEditDelta {
        let firstStart = editedRangeBefore.location
        let firstOldEnd = firstStart + editedRangeBefore.length
        let firstNewEnd = firstStart + replacementLength
        let lengthDelta = replacementLength - editedRangeBefore.length

        let nextStart = next.editedRangeBefore.location
        let nextEnd = nextStart + next.editedRangeBefore.length

        let mergedStart = min(firstStart, nextStart)
        let nextEndInOriginal: Int
        if nextEnd >= firstNewEnd {
            nextEndInOriginal = nextEnd - lengthDelta
        } else if nextEnd >= firstStart {
            nextEndInOriginal = firstOldEnd
        } else {
            nextEndInOriginal = nextEnd
        }
        let mergedOldEnd = max(firstOldEnd, nextEndInOriginal)
        let totalLengthDelta = lengthDelta + (next.replacementLength - next.editedRangeBefore.length)
        let mergedOldLength = max(0, mergedOldEnd - mergedStart)
        let mergedNewLength = max(0, mergedOldLength + totalLengthDelta)

        return BSLayoutEditDelta(
            editedRangeBefore: BSTextUTF16Range(location: mergedStart, length: mergedOldLength),
            replacementLength: mergedNewLength
        )
    }
}

/// Result returned by `BSParagraphLayoutEngine.layout(...)`.
public struct BSLayoutResult: Sendable {
    public let snapshot: BSLayoutSnapshot
    public let dirtyParagraphCount: Int
    public let reusedParagraphCount: Int
    public let fallbackReason: BSLayoutFallbackReason?

    public init(
        snapshot: BSLayoutSnapshot,
        dirtyParagraphCount: Int,
        reusedParagraphCount: Int,
        fallbackReason: BSLayoutFallbackReason?
    ) {
        self.snapshot = snapshot
        self.dirtyParagraphCount = dirtyParagraphCount
        self.reusedParagraphCount = reusedParagraphCount
        self.fallbackReason = fallbackReason
    }
}

/// Truly immutable, `Sendable` layout snapshot containing zero `UIView` / `CALayer` / closure references.
public struct BSLayoutSnapshot: Sendable {
    public let id: UInt64
    public let container: BSContainerSpec
    public let metrics: BSTextRenderContext
    public let textLength: Int
    public let paragraphs: [BSParagraphFragment]
    public let textBoundingRect: CGRect
    public let textBoundingSize: CGSize
    public let visibleRange: BSTextUTF16Range
    public let lineCount: Int
    public let rowCount: Int
    public let needTruncation: Bool
    public let truncatedLine: BSLineFragment?
    public let truncatedLineParagraphOffset: CGPoint
    public let drawFlags: BSLayoutDrawFlags
    public let attachments: [BSAttachmentPlacement]
    public let highlights: [BSHighlightRegion]
    public let estimatedByteCost: Int

    public init(
        id: UInt64,
        container: BSContainerSpec,
        metrics: BSTextRenderContext,
        textLength: Int,
        paragraphs: [BSParagraphFragment],
        textBoundingRect: CGRect,
        textBoundingSize: CGSize,
        visibleRange: BSTextUTF16Range,
        lineCount: Int,
        rowCount: Int,
        needTruncation: Bool,
        truncatedLine: BSLineFragment?,
        truncatedLineParagraphOffset: CGPoint,
        drawFlags: BSLayoutDrawFlags,
        attachments: [BSAttachmentPlacement],
        highlights: [BSHighlightRegion],
        estimatedByteCost: Int
    ) {
        self.id = id
        self.container = container
        self.metrics = metrics
        self.textLength = textLength
        self.paragraphs = paragraphs
        self.textBoundingRect = textBoundingRect
        self.textBoundingSize = textBoundingSize
        self.visibleRange = visibleRange
        self.lineCount = lineCount
        self.rowCount = rowCount
        self.needTruncation = needTruncation
        self.truncatedLine = truncatedLine
        self.truncatedLineParagraphOffset = truncatedLineParagraphOffset
        self.drawFlags = drawFlags
        self.attachments = attachments
        self.highlights = highlights
        self.estimatedByteCost = estimatedByteCost
    }
}
