//
//  TextLayout.swift
//  BSText
//
//  Created by BlueSky on 2018/12/5.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import BSTextCore
import UIKit
import os

package struct RowEdge {
    var head: CGFloat = 0
    var foot: CGFloat = 0
}

/**
 TextLayout class is a readonly class stores text layout result.
 All the property in this class is readonly, and should not be changed.
 The methods in this class is thread-safe (except some of the draw methods).
 
 example: (layout with a circle exclusion path)
 
 ┌──────────────────────────┐  <------ container
 │ [--------Line0--------]  │  <- Row0
 │ [--------Line1--------]  │  <- Row1
 │ [-Line2-]     [-Line3-]  │  <- Row2
 │ [-Line4]       [Line5-]  │  <- Row3
 │ [-Line6-]     [-Line7-]  │  <- Row4
 │ [--------Line8--------]  │  <- Row5
 │ [--------Line9--------]  │  <- Row6
 └──────────────────────────┘
 */
public final class TextLayout: NSObject, NSCoding, NSCopying, NSSecureCoding, Sendable {

    private struct Storage {
        var container: TextContainer?
        var text: NSAttributedString?
        var range = NSRange(location: 0, length: 0)
        var frameSetter: CTFramesetter?
        var frame: CTFrame?
        var lines: [TextLine] = []
        var truncatedLine: TextLine?
        var attachments: [TextAttachment]?
        var attachmentRanges: [NSValue]?
        var attachmentRects: [NSValue]?
        var attachmentContentsSet: Set<AnyHashable>?
        var rowCount: Int = 0
        var visibleRange = NSRange(location: 0, length: 0)
        var textBoundingRect = CGRect.zero
        var textBoundingSize = CGSize.zero
        var containsHighlight = false
        var needDrawBlockBorder = false
        var needDrawBackgroundBorder = false
        var needDrawShadow = false
        var needDrawUnderline = false
        var needDrawText = false
        var needDrawAttachment = false
        var needDrawInnerShadow = false
        var needDrawStrikethrough = false
        var needDrawBorder = false
        var needTruncation = false
        var lineRowsIndex: [Int] = []
        var lineRowsEdge: [RowEdge] = []
        var cachedSnapshot: BSLayoutSnapshot?
    }

    private static let snapshotIDCounter = OSAllocatedUnfairLock<UInt64>(initialState: 0)

    private static func nextSnapshotID() -> UInt64 {
        snapshotIDCounter.withLock { value in
            value &+= 1
            return value
        }
    }

    private let storage = OSAllocatedUnfairLock<Storage>(uncheckedState: Storage())

    // MARK: - Text layout attributes

    ///=============================================================================
    /// @name Text layout attributes
    ///=============================================================================

    ///< The text container
    @objc public private(set) var container: TextContainer {
        get {
            storage.withLockUnchecked { s in
                if let c = s.container { return c }
                let created = TextContainer()
                s.container = created
                return created
            }
        }
        set {
            storage.withLockUnchecked { $0.container = newValue }
        }
    }
    ///< The full text
    @objc public private(set) var text: NSAttributedString? {
        get { storage.withLockUnchecked { $0.text } }
        set { storage.withLockUnchecked { $0.text = newValue } }
    }
    ///< The text range in full text
    @objc public private(set) var range: NSRange {
        get { storage.withLockUnchecked { $0.range } }
        set { storage.withLockUnchecked { $0.range = newValue } }
    }
    ///< CTFrameSetter
    @objc public private(set) var frameSetter: CTFramesetter {
        get {
            storage.withLockUnchecked { s in
                if let fs = s.frameSetter { return fs }
                let created = CTFramesetterCreateWithAttributedString(NSAttributedString(string: ""))
                s.frameSetter = created
                return created
            }
        }
        set {
            storage.withLockUnchecked { $0.frameSetter = newValue }
        }
    }
    ///< CTFrame
    @objc public private(set) var frame: CTFrame {
        get {
            storage.withLockUnchecked { s in
                if let f = s.frame { return f }
                let ctSetter = CTFramesetterCreateWithAttributedString(NSAttributedString(string: ""))
                let ctFrame = CTFramesetterCreateFrame(ctSetter, TextUtilities.textCFRange(from: NSRange(location: 0, length: 0)), UIBezierPath().cgPath, [:] as CFDictionary)
                s.frame = ctFrame
                return ctFrame
            }
        }
        set {
            storage.withLockUnchecked { $0.frame = newValue }
        }
    }
    ///< Array of `TextLine`, no truncated
    @objc public private(set) var lines: [TextLine] {
        get { storage.withLockUnchecked { $0.lines } }
        set { storage.withLockUnchecked { $0.lines = newValue } }
    }
    ///< TextLine with truncated token, or nil
    @objc public private(set) var truncatedLine: TextLine? {
        get { storage.withLockUnchecked { $0.truncatedLine } }
        set { storage.withLockUnchecked { $0.truncatedLine = newValue } }
    }
    ///< Array of `TextAttachment`
    @objc public private(set) var attachments: [TextAttachment]? {
        get { storage.withLockUnchecked { $0.attachments } }
        set { storage.withLockUnchecked { $0.attachments = newValue } }
    }
    ///< Array of NSRange(wrapped by NSValue) in text
    @objc public private(set) var attachmentRanges: [NSValue]? {
        get { storage.withLockUnchecked { $0.attachmentRanges } }
        set { storage.withLockUnchecked { $0.attachmentRanges = newValue } }
    }
    ///< Array of CGRect(wrapped by NSValue) in container
    @objc public private(set) var attachmentRects: [NSValue]? {
        get { storage.withLockUnchecked { $0.attachmentRects } }
        set { storage.withLockUnchecked { $0.attachmentRects = newValue } }
    }
    ///< Set of Attachment (UIImage/UIView/CALayer)
    @objc public private(set) var attachmentContentsSet: Set<AnyHashable>? {
        get { storage.withLockUnchecked { $0.attachmentContentsSet } }
        set { storage.withLockUnchecked { $0.attachmentContentsSet = newValue } }
    }
    ///< Number of rows
    @objc public private(set) var rowCount: Int {
        get { storage.withLockUnchecked { $0.rowCount } }
        set { storage.withLockUnchecked { $0.rowCount = newValue } }
    }
    ///< Visible text range
    @objc public private(set) var visibleRange: NSRange {
        get { storage.withLockUnchecked { $0.visibleRange } }
        set { storage.withLockUnchecked { $0.visibleRange = newValue } }
    }
    ///< Bounding rect (glyphs)
    @objc public private(set) var textBoundingRect: CGRect {
        get { storage.withLockUnchecked { $0.textBoundingRect } }
        set { storage.withLockUnchecked { $0.textBoundingRect = newValue } }
    }
    ///< Bounding size (glyphs and insets, ceil to pixel)
    @objc public private(set) var textBoundingSize: CGSize {
        get { storage.withLockUnchecked { $0.textBoundingSize } }
        set { storage.withLockUnchecked { $0.textBoundingSize = newValue } }
    }
    ///< Has highlight attribute
    @objc public private(set) var containsHighlight: Bool {
        get { storage.withLockUnchecked { $0.containsHighlight } }
        set { storage.withLockUnchecked { $0.containsHighlight = newValue } }
    }
    ///< Has block border attribute
    @objc public private(set) var needDrawBlockBorder: Bool {
        get { storage.withLockUnchecked { $0.needDrawBlockBorder } }
        set { storage.withLockUnchecked { $0.needDrawBlockBorder = newValue } }
    }
    ///< Has background border attribute
    @objc public private(set) var needDrawBackgroundBorder: Bool {
        get { storage.withLockUnchecked { $0.needDrawBackgroundBorder } }
        set { storage.withLockUnchecked { $0.needDrawBackgroundBorder = newValue } }
    }
    ///< Has shadow attribute
    @objc public private(set) var needDrawShadow: Bool {
        get { storage.withLockUnchecked { $0.needDrawShadow } }
        set { storage.withLockUnchecked { $0.needDrawShadow = newValue } }
    }
    ///< Has underline attribute
    @objc public private(set) var needDrawUnderline: Bool {
        get { storage.withLockUnchecked { $0.needDrawUnderline } }
        set { storage.withLockUnchecked { $0.needDrawUnderline = newValue } }
    }
    ///< Has visible text
    @objc public private(set) var needDrawText: Bool {
        get { storage.withLockUnchecked { $0.needDrawText } }
        set { storage.withLockUnchecked { $0.needDrawText = newValue } }
    }
    ///< Has attachment attribute
    @objc public private(set) var needDrawAttachment: Bool {
        get { storage.withLockUnchecked { $0.needDrawAttachment } }
        set { storage.withLockUnchecked { $0.needDrawAttachment = newValue } }
    }
    ///< Has inner shadow attribute
    @objc public private(set) var needDrawInnerShadow: Bool {
        get { storage.withLockUnchecked { $0.needDrawInnerShadow } }
        set { storage.withLockUnchecked { $0.needDrawInnerShadow = newValue } }
    }
    ///< Has strickthrough attribute
    @objc public private(set) var needDrawStrikethrough: Bool {
        get { storage.withLockUnchecked { $0.needDrawStrikethrough } }
        set { storage.withLockUnchecked { $0.needDrawStrikethrough = newValue } }
    }
    ///< Has border attribute
    @objc public private(set) var needDrawBorder: Bool {
        get { storage.withLockUnchecked { $0.needDrawBorder } }
        set { storage.withLockUnchecked { $0.needDrawBorder = newValue } }
    }
    ///< Whether the text does not fit in the container.
    @objc public private(set) var needTruncation: Bool {
        get { storage.withLockUnchecked { $0.needTruncation } }
        set { storage.withLockUnchecked { $0.needTruncation = newValue } }
    }

    package var lineRowsIndex: [Int] {
        get { storage.withLockUnchecked { $0.lineRowsIndex } }
        set { storage.withLockUnchecked { $0.lineRowsIndex = newValue } }
    }
    ///< top-left origin
    package var lineRowsEdge: [RowEdge] {
        get { storage.withLockUnchecked { $0.lineRowsEdge } }
        set { storage.withLockUnchecked { $0.lineRowsEdge = newValue } }
    }

    /// Immutable `BSLayoutSnapshot` backing this layout (cached on first access when built via legacy path).
    public var snapshot: BSLayoutSnapshot {
        if let existing = storage.withLockUnchecked({ $0.cachedSnapshot }) {
            return existing
        }
        let built = _buildSnapshot()
        storage.withLockUnchecked { $0.cachedSnapshot = built }
        return built
    }

    /// Distance from layout top edge to the first visible line's baseline.
    public var firstLineBaselineOffset: CGFloat? {
        return snapshot.firstLineBaselineY
    }

    /// Distance from layout top edge to the last visible line's baseline.
    public var lastLineBaselineOffset: CGFloat? {
        return snapshot.lastLineBaselineY
    }

    private func _buildSnapshot() -> BSLayoutSnapshot {
        let s = storage.withLockUnchecked { $0 }
        let c = s.container ?? TextContainer()
        let spec = c.toContainerSpec()
        let insets = spec.insets
        let textLen = s.text?.length ?? 0

        var lineFragments: [BSLineFragment] = []
        lineFragments.reserveCapacity(s.lines.count)
        for line in s.lines {
            guard let ctLine = line.ctLine else { continue }
            let localBaseline = CGPoint(x: line.position.x - insets.left, y: line.position.y - insets.top)
            let localBounds = CGRect(
                x: line.bounds.origin.x - insets.left,
                y: line.bounds.origin.y - insets.top,
                width: line.bounds.size.width,
                height: line.bounds.size.height
            )
            let runs = CTLineGetGlyphRuns(ctLine)
            let rCount = CFArrayGetCount(runs)
            var metrics = [BSGlyphRunMetrics]()
            metrics.reserveCapacity(rCount)
            for r in 0..<rCount {
                let run = Unmanaged<CTRun>.fromOpaque(CFArrayGetValueAtIndex(runs, r)).takeUnretainedValue()
                let cfRange = CTRunGetStringRange(run)
                var rAsc: CGFloat = 0, rDesc: CGFloat = 0, rLead: CGFloat = 0
                let rWidth = CGFloat(CTRunGetTypographicBounds(run, CFRangeMake(0, 0), &rAsc, &rDesc, &rLead))
                var rPos = CGPoint.zero
                CTRunGetPositions(run, CFRangeMake(0, 1), &rPos)
                let attrs = CTRunGetAttributes(run) as? [AnyHashable: Any]
                let attIdx = (attrs?[BSTextAttachmentIndexAttributeName] as? NSNumber)?.intValue
                let isRTL = (CTRunGetStatus(run).rawValue & CTRunStatus.rightToLeft.rawValue) != 0
                let runBounds = line.vertical
                    ? CGRect(x: localBaseline.x + rPos.y - rDesc, y: localBaseline.y + rPos.x, width: rAsc + rDesc, height: rWidth)
                    : CGRect(x: localBaseline.x + rPos.x, y: localBaseline.y - rPos.y - rAsc, width: rWidth, height: rAsc + rDesc)
                metrics.append(BSGlyphRunMetrics(
                    runIndex: r,
                    localStringRange: BSTextUTF16Range(location: cfRange.location, length: cfRange.length),
                    typographicBounds: runBounds,
                    ascent: rAsc,
                    descent: rDesc,
                    leading: rLead,
                    width: rWidth,
                    attachmentIndex: attIdx,
                    isRTL: isRTL
                ))
            }
            lineFragments.append(BSLineFragment(
                localLineIndex: line.index,
                localRowIndex: line.row,
                localStringRange: BSTextUTF16Range(line.range),
                localBaselinePosition: localBaseline,
                ascent: line.ascent,
                descent: line.descent,
                leading: line.leading,
                width: line.width,
                trailingWhitespaceWidth: line.trailingWhitespaceWidth,
                firstGlyphPosition: 0,
                localBounds: localBounds,
                isVertical: line.vertical,
                runMetrics: metrics,
                ctLine: BSImmutableCTLine(ctLine)
            ))
        }

        let para = BSParagraphFragment(
            paragraphIndex: 0,
            stringRange: BSTextUTF16Range(location: 0, length: textLen),
            originY: 0,
            height: max(0, s.textBoundingRect.height),
            startLineIndex: 0,
            startRowIndex: 0,
            contentFingerprint: 0,
            isWholeContainerFallback: true,
            lines: lineFragments
        )

        var truncatedFragment: BSLineFragment? = nil
        if let truncLine = s.truncatedLine, let ctLine = truncLine.ctLine {
            let localBaseline = CGPoint(x: truncLine.position.x - insets.left, y: truncLine.position.y - insets.top)
            let localBounds = CGRect(
                x: truncLine.bounds.origin.x - insets.left,
                y: truncLine.bounds.origin.y - insets.top,
                width: truncLine.bounds.size.width,
                height: truncLine.bounds.size.height
            )
            truncatedFragment = BSLineFragment(
                localLineIndex: truncLine.index,
                localRowIndex: truncLine.row,
                localStringRange: BSTextUTF16Range(truncLine.range),
                localBaselinePosition: localBaseline,
                ascent: truncLine.ascent,
                descent: truncLine.descent,
                leading: truncLine.leading,
                width: truncLine.width,
                trailingWhitespaceWidth: truncLine.trailingWhitespaceWidth,
                firstGlyphPosition: 0,
                localBounds: localBounds,
                isVertical: truncLine.vertical,
                runMetrics: [],
                ctLine: BSImmutableCTLine(ctLine)
            )
        }

        var flags: BSLayoutDrawFlags = []
        if s.needDrawText { flags.insert(.hasText) }
        if s.containsHighlight { flags.insert(.hasHighlight) }
        if s.needDrawBlockBorder { flags.insert(.hasBlockBorder) }
        if s.needDrawBackgroundBorder { flags.insert(.hasBackgroundBorder) }
        if s.needDrawShadow { flags.insert(.hasShadow) }
        if s.needDrawUnderline { flags.insert(.hasUnderline) }
        if s.needDrawAttachment { flags.insert(.hasAttachment) }
        if s.needDrawInnerShadow { flags.insert(.hasInnerShadow) }
        if s.needDrawStrikethrough { flags.insert(.hasStrikethrough) }
        if s.needDrawBorder { flags.insert(.hasBorder) }

        var attPlacements = [BSAttachmentPlacement]()
        if let atts = s.attachments, let ranges = s.attachmentRanges, let rects = s.attachmentRects {
            let count = min(atts.count, min(ranges.count, rects.count))
            for i in 0..<count {
                let nsRange = ranges[i].rangeValue
                let spec = s.text.flatMap { t in
                    nsRange.location >= 0 && nsRange.location < t.length
                        ? t.attribute(.bsAttachmentSpec, at: nsRange.location, effectiveRange: nil) as? BSAttachmentSpec
                        : nil
                }
                attPlacements.append(BSAttachmentPlacement(
                    id: spec?.id,
                    attachmentIndex: i,
                    stringRange: BSTextUTF16Range(nsRange),
                    rect: rects[i].cgRectValue,
                    spec: spec
                ))
            }
        }

        let estimatedCost = max(256, textLen * 2 + lineFragments.count * 256)
        return BSLayoutSnapshot(
            id: Self.nextSnapshotID(),
            container: spec,
            metrics: BSTextRenderContext(displayScale: TextUtilities.textScreenScale),
            textLength: textLen,
            paragraphs: [para],
            textBoundingRect: s.textBoundingRect,
            textBoundingSize: s.textBoundingSize,
            visibleRange: BSTextUTF16Range(s.visibleRange),
            lineCount: s.lines.count,
            rowCount: s.rowCount,
            needTruncation: s.needTruncation,
            truncatedLine: truncatedFragment,
            truncatedLineParagraphOffset: .zero,
            drawFlags: flags,
            attachments: attPlacements,
            highlights: [],
            estimatedByteCost: estimatedCost
        )
    }

    /// Projects an already-computed `BSLayoutSnapshot` into a `TextLayout` without invoking `CTFramesetter`.
    package convenience init?(
        snapshot: BSLayoutSnapshot,
        container: TextContainer,
        text: NSAttributedString,
        range: NSRange
    ) {
        guard let containerCopy = container.copy() as? TextContainer,
              let textCopy = text.copy() as? NSAttributedString else {
            return nil
        }
        containerCopy.readonly = true
        self.init(container: containerCopy)

        var attachmentTable: [TextAttachment] = []
        if textCopy.length > 0 {
            textCopy.enumerateAttribute(.bsAttachment, in: NSRange(location: 0, length: textCopy.length), options: []) { value, _, _ in
                if let att = value as? TextAttachment {
                    attachmentTable.append(att)
                }
            }
        }

        let insets = snapshot.container.insets
        let isVertical = snapshot.container.isVerticalForm
        var lines_ = [TextLine]()
        lines_.reserveCapacity(snapshot.lineCount)
        var lineIndex = 0
        for para in snapshot.paragraphs {
            let ctOffset = para.ctStringOffset()
            for frag in para.lines {
                let globalPos = para.globalBaselinePosition(for: frag, insets: insets)
                let line = TextLine.lineWith(
                    ctLine: frag.ctLine.ctLine,
                    position: globalPos,
                    vertical: frag.isVertical,
                    attachments: attachmentTable.isEmpty ? nil : attachmentTable,
                    ctStringOffset: ctOffset
                )
                line.index = lineIndex
                line.row = para.startRowIndex + frag.localRowIndex
                lines_.append(line)
                lineIndex += 1
            }
        }

        var truncatedLine_: TextLine? = nil
        if let truncFrag = snapshot.truncatedLine {
            let lastParaOffset = snapshot.paragraphs.last?.ctStringOffset() ?? 0
            let pos = CGPoint(
                x: insets.left + snapshot.truncatedLineParagraphOffset.x + truncFrag.localBaselinePosition.x,
                y: insets.top + snapshot.truncatedLineParagraphOffset.y + truncFrag.localBaselinePosition.y
            )
            let tLine = TextLine.lineWith(
                ctLine: truncFrag.ctLine.ctLine,
                position: pos,
                vertical: truncFrag.isVertical,
                attachments: attachmentTable.isEmpty ? nil : attachmentTable,
                ctStringOffset: lastParaOffset
            )
            tLine.index = max(0, lines_.count - 1)
            tLine.row = max(0, snapshot.rowCount - 1)
            truncatedLine_ = tLine
        }

        var rowCount_ = snapshot.rowCount
        if rowCount_ == 0 && !lines_.isEmpty {
            rowCount_ = (lines_.last?.row ?? 0) + 1
        }
        var lineRowsEdge_ = Array(repeating: RowEdge(head: 0, foot: 0), count: rowCount_)
        var lineRowsIndex_ = Array(repeating: 0, count: rowCount_)
        if rowCount_ > 0 && !lines_.isEmpty {
            var lastRowIdx = -1
            var lastHead: CGFloat = 0
            var lastFoot: CGFloat = 0
            for (i, line) in lines_.enumerated() {
                let rect = line.bounds
                if line.row != lastRowIdx {
                    if lastRowIdx >= 0 && lastRowIdx < rowCount_ {
                        lineRowsEdge_[lastRowIdx] = RowEdge(head: lastHead, foot: lastFoot)
                    }
                    lastRowIdx = line.row
                    if lastRowIdx < rowCount_ {
                        lineRowsIndex_[lastRowIdx] = i
                    }
                    if isVertical {
                        lastHead = rect.origin.x + rect.size.width
                        lastFoot = lastHead - rect.size.width
                    } else {
                        lastHead = rect.origin.y
                        lastFoot = lastHead + rect.size.height
                    }
                } else {
                    if isVertical {
                        lastHead = max(lastHead, rect.origin.x + rect.size.width)
                        lastFoot = min(lastFoot, rect.origin.x)
                    } else {
                        lastHead = min(lastHead, rect.origin.y)
                        lastFoot = max(lastFoot, rect.origin.y + rect.size.height)
                    }
                }
            }
            if lastRowIdx >= 0 && lastRowIdx < rowCount_ {
                lineRowsEdge_[lastRowIdx] = RowEdge(head: lastHead, foot: lastFoot)
            }
            if rowCount_ > 1 {
                for i in 1..<rowCount_ {
                    let mid = (lineRowsEdge_[i - 1].foot + lineRowsEdge_[i].head) * 0.5
                    lineRowsEdge_[i].head = mid
                    lineRowsEdge_[i - 1].foot = mid
                }
            }
        }

        var attachments_ = [TextAttachment]()
        var attachmentRanges_ = [NSValue]()
        var attachmentRects_ = [NSValue]()
        var attachmentContentsSet_ = Set<AnyHashable>()
        for i in 0..<lines_.count {
            var line = lines_[i]
            if let t = truncatedLine_, t.index == line.index {
                line = t
            }
            if let atts = line.attachments, !atts.isEmpty {
                attachments_.append(contentsOf: atts)
                if let r = line.attachmentRanges { attachmentRanges_.append(contentsOf: r) }
                if let rc = line.attachmentRects { attachmentRects_.append(contentsOf: rc) }
                for att in atts {
                    if let c = att.content as? AnyHashable {
                        attachmentContentsSet_.insert(c)
                    }
                }
            }
        }

        let flags = snapshot.drawFlags
        self.storage.withLockUnchecked { s in
            s.text = textCopy
            s.container = containerCopy
            s.range = range
            s.lines = lines_
            s.truncatedLine = truncatedLine_
            s.attachments = attachments_.isEmpty ? nil : attachments_
            s.attachmentRanges = attachmentRanges_.isEmpty ? nil : attachmentRanges_
            s.attachmentRects = attachmentRects_.isEmpty ? nil : attachmentRects_
            s.attachmentContentsSet = attachmentContentsSet_
            s.rowCount = rowCount_
            s.visibleRange = snapshot.visibleRange.nsRange
            s.textBoundingRect = snapshot.textBoundingRect
            s.textBoundingSize = snapshot.textBoundingSize
            s.needTruncation = snapshot.needTruncation
            s.needDrawText = flags.contains(.hasText)
            s.containsHighlight = flags.contains(.hasHighlight)
            s.needDrawBlockBorder = flags.contains(.hasBlockBorder)
            s.needDrawBackgroundBorder = flags.contains(.hasBackgroundBorder)
            s.needDrawShadow = flags.contains(.hasShadow)
            s.needDrawUnderline = flags.contains(.hasUnderline)
            s.needDrawAttachment = flags.contains(.hasAttachment)
            s.needDrawInnerShadow = flags.contains(.hasInnerShadow)
            s.needDrawStrikethrough = flags.contains(.hasStrikethrough)
            s.needDrawBorder = flags.contains(.hasBorder)
            s.lineRowsEdge = lineRowsEdge_
            s.lineRowsIndex = lineRowsIndex_
            s.cachedSnapshot = snapshot
        }
    }

    private override init() {
        super.init()
    }

    private convenience init(container: TextContainer) {
        self.init()
        self.container = container
    }

    deinit {
        guard !Thread.isMainThread else { return }
        let snapshot = storage.withLockUnchecked { ($0.attachmentContentsSet, $0.attachments) }
        var objectsToRelease: [AnyObject] = []
        if let contents = snapshot.0 {
            for item in contents {
                if item is UIView || item is CALayer {
                    objectsToRelease.append(item as AnyObject)
                }
            }
        }
        if let atts = snapshot.1 {
            for attachment in atts {
                if let content = attachment.content, (content is UIView || content is CALayer) {
                    let obj = content as AnyObject
                    if !objectsToRelease.contains(where: { $0 === obj }) {
                        objectsToRelease.append(obj)
                    }
                }
            }
        }
        guard !objectsToRelease.isEmpty else { return }
        let box = OSAllocatedUnfairLock<[AnyObject]>(uncheckedState: objectsToRelease)
        DispatchQueue.main.async {
            _ = box.withLockUnchecked { $0 }
        }
    }
    
    // MARK: - Generate text layout
    ///=============================================================================
    /// @name Generate text layout
    ///=============================================================================
    /**
     Generate a layout with the given container size and text.
     
     @param containerSize The text container's size
     @param text The text (if nil, returns nil).
     @return A new layout, or nil when an error occurs.
     */
    @objc(initWithContainerSize:text:)
    public convenience init?(containerSize: CGSize, text: NSAttributedString?) {
        let container = TextContainer.container(with: containerSize)
        self.init(container: container, text: text)
    }
    
    /**
     Generate a layout with the given container and text.
     
     @param container The text container (if nil, returns nil).
     @param text      The text (if nil, returns nil).
     @return A new layout, or nil when an error occurs.
     */
    @objc(initWithContainer:text:)
    public convenience init?(container: TextContainer?, text: NSAttributedString?) {
        self.init(container: container, text: text, range: NSRange(location: 0, length: text?.length ?? 0))
    }
    
    /**
     Generate a layout with the given container and text.
     
     @param container The text container (if nil, returns nil).
     @param text      The text (if nil, returns nil).
     @param range     The text range (if out of range, returns nil). If the
     length of the range is 0, it means the length is no limit.
     @return A new layout, or nil when an error occurs.
     */
    @objc(initWithContainer:text:range:)
    public convenience init?(container: TextContainer?, text: NSAttributedString?, range: NSRange) {
        
        guard let t = text?.mutableCopy() as? NSMutableAttributedString, let c = container?.copy() as? TextContainer else {
            return nil
        }
        if range.location + range.length > t.length {
            return nil
        }
        self.init(container: c)
        
        var cgPath: CGPath
        var cgPathBox = CGRect.zero
        var isVerticalForm = false
        var rowMaySeparated = false
        var frameAttrs = [AnyHashable : AnyObject]()
        
        
        var ctLines: CFArray? = nil
        var lineOrigins: UnsafeMutablePointer<CGPoint>? = nil
        var lineCount: Int = 0
        var lines_ = [TextLine]()
        var attachments_: [TextAttachment]? = nil
        var attachmentRanges_: [NSValue]? = nil
        var attachmentRects_: [NSValue]? = nil
        var attachmentContentsSet_: Set<AnyHashable>? = nil
        var needTruncation = false
        var truncationToken: NSAttributedString? = nil
        var truncatedLine_: TextLine? = nil
        var lineRowsEdge_ = [RowEdge]()
        var lineRowsIndex_ = [Int]()
        
        var maximumNumberOfRows: Int = 0
        var constraintSizeIsExtended = false
        var constraintRectBeforeExtended = CGRect.zero
        
        c.readonly = true
        maximumNumberOfRows = c.maximumNumberOfRows
        
        if needFixJoinedEmojiBug {
            t._bs_setClearColorToJoinedEmoji()
        }
        
        self.text = (t.copy() as? NSAttributedString) ?? text
        self.container = c
        self.range = range
        isVerticalForm = c.isVerticalForm
        // set cgPath and cgPathBox
        if c.path == nil && (c.exclusionPaths?.count ?? 0) == 0 {
            if c.size.width <= 0 || c.size.height <= 0 {
                lineOrigins?.deallocate()
                return nil
            }
            var rect = CGRect.zero
            rect.size = c.size
            if needFixLayoutSizeBug && !c.isVerticalForm {
                constraintSizeIsExtended = true
                constraintRectBeforeExtended = rect.inset(by: c.insets)
                constraintRectBeforeExtended = constraintRectBeforeExtended.standardized
                rect.size.height = TextContainer.textContainerMaxSize.height
            }
            rect = rect.inset(by: c.insets)
            rect = rect.standardized
            cgPathBox = rect
            rect = rect.applying(CGAffineTransform(scaleX: 1, y: -1))
            cgPath = CGPath(rect: rect, transform: nil) // let CGPathIsRect() returns true
            
        } else if (c.path != nil) && c.path!.cgPath.isRect(&cgPathBox) && c.exclusionPaths?.count ?? 0 == 0 {
            
            let rect: CGRect = cgPathBox.applying(CGAffineTransform(scaleX: 1, y: -1))
            cgPath = CGPath(rect: rect, transform: nil) // let CGPathIsRect() returns true
            
        } else {
            rowMaySeparated = true
            var path: CGMutablePath
            if c.path != nil {
                path = c.path!.cgPath.mutableCopy()!
            } else {
                var rect = CGRect.zero
                rect.size = c.size
                rect = rect.inset(by: c.insets)
                let rectPath = CGPath(rect: rect, transform: nil)
                path = rectPath.mutableCopy()!
            }
            if true {   // path != nil
                if let e = self.container.exclusionPaths {
                    for onePath in e {
                        path.addPath(onePath.cgPath, transform: .identity)
                    }
                }
                cgPathBox = path.boundingBoxOfPath
                var trans = CGAffineTransform(scaleX: 1, y: -1)
                let transPath = path.mutableCopy(using: &trans)!
                path = transPath
            }
            cgPath = path
        }
        
        // frame setter config
        if c.pathFillEvenOdd == false {
            frameAttrs[kCTFramePathFillRuleAttributeName] = NSNumber(value: CTFramePathFillRule.windingNumber.rawValue)
        }
        if c.pathLineWidth > 0 {
            frameAttrs[kCTFramePathWidthAttributeName] = NSNumber(value: Float(c.pathLineWidth))
        }
        if c.isVerticalForm == true {
            frameAttrs[kCTFrameProgressionAttributeName] = NSNumber(value: CTFrameProgression.rightToLeft.rawValue)
        }
        // Build a CoreText-safe copy with TextHighlight stripped and TextAttachment moved to a side table
        // so CoreText's internal caches cannot retain UIView/CALayer attachments or highlight closures.
        var attachmentTable: [TextAttachment] = []
        func sanitizeForCoreText(_ source: NSAttributedString) -> NSMutableAttributedString {
            let sanitized = (source.mutableCopy() as? NSMutableAttributedString) ?? NSMutableAttributedString(attributedString: source)
            let fullLength = sanitized.length
            guard fullLength > 0 else { return sanitized }
            var highlightRanges: [NSRange] = []
            var attachmentEntries: [(NSRange, TextAttachment)] = []
            sanitized.enumerateAttributes(in: NSRange(location: 0, length: fullLength), options: []) { attrs, attrRange, _ in
                if attrs[NSAttributedString.Key(rawValue: TextAttribute.textHighlightAttributeName)] != nil {
                    highlightRanges.append(attrRange)
                }
                if let attachment = attrs[NSAttributedString.Key(rawValue: TextAttribute.textAttachmentAttributeName)] as? TextAttachment {
                    attachmentEntries.append((attrRange, attachment))
                }
            }
            let highlightKey = NSAttributedString.Key(rawValue: TextAttribute.textHighlightAttributeName)
            let attachmentKey = NSAttributedString.Key(rawValue: TextAttribute.textAttachmentAttributeName)
            let indexKey = NSAttributedString.Key(rawValue: BSTextAttachmentIndexAttributeName)
            for hr in highlightRanges {
                sanitized.removeAttribute(highlightKey, range: hr)
            }
            for (ar, attachment) in attachmentEntries {
                let idx = attachmentTable.count
                attachmentTable.append(attachment)
                sanitized.removeAttribute(attachmentKey, range: ar)
                sanitized.addAttribute(indexKey, value: NSNumber(value: idx), range: ar)
            }
            return sanitized
        }
        let ctText = sanitizeForCoreText(t)

        // create CoreText objects
        let ctSetter = CTFramesetterCreateWithAttributedString(ctText)
        let ctFrame = CTFramesetterCreateFrame(ctSetter, TextUtilities.textCFRange(from: range), cgPath, frameAttrs as CFDictionary)
        
        ctLines = CTFrameGetLines(ctFrame)
        lineCount = CFArrayGetCount(ctLines)
        if lineCount > 0 {
            lineOrigins = UnsafeMutablePointer<CGPoint>.allocate(capacity: lineCount)
            CTFrameGetLineOrigins(ctFrame, CFRangeMake(0, lineCount), lineOrigins!)
        }
        
        var textBoundingRect_ = CGRect.zero
        var hasBoundingRect = false
        var textBoundingSize_ = CGSize.zero
        var rowIdx: Int = -1
        var rowCount_: Int = 0
        var lastRect = CGRect(x: 0, y: CGFloat(-Float.greatestFiniteMagnitude), width: 0, height: 0)
        var lastPosition = CGPoint(x: 0, y: CGFloat(-Float.greatestFiniteMagnitude))
        if isVerticalForm {
            lastRect = CGRect(x: CGFloat(Float.greatestFiniteMagnitude), y: 0, width: 0, height: 0)
            lastPosition = CGPoint(x: CGFloat(Float.greatestFiniteMagnitude), y: 0)
        }
        
        
        // calculate line frame
        var lineCurrentIdx: Int = 0;
        for i in 0..<lineCount {
            let ctLine = unsafeBitCast(CFArrayGetValueAtIndex(ctLines, i), to: CTLine.self)
            let ctRuns = CTLineGetGlyphRuns(ctLine)
            if CFArrayGetCount(ctRuns) == 0 {
                continue
            }
            // CoreText coordinate system
            let ctLineOrigin: CGPoint = lineOrigins![i]
            // UIKit coordinate system
            var position = CGPoint.zero
            position.x = cgPathBox.origin.x + ctLineOrigin.x
            position.y = cgPathBox.size.height + cgPathBox.origin.y - ctLineOrigin.y
            let line = TextLine.lineWith(ctLine: ctLine, position: position, vertical: isVerticalForm, attachments: attachmentTable.isEmpty ? nil : attachmentTable)
            let rect: CGRect = line.bounds
            if constraintSizeIsExtended {
                if isVerticalForm {
                    if rect.origin.x + rect.size.width > constraintRectBeforeExtended.origin.x + constraintRectBeforeExtended.size.width {
                        break
                    }
                } else {
                    if rect.origin.y + rect.size.height > constraintRectBeforeExtended.origin.y + constraintRectBeforeExtended.size.height {
                        break
                    }
                }
            }
            
            var newRow = true
            if rowMaySeparated && position.x != lastPosition.x {
                if isVerticalForm {
                    if rect.size.width > lastRect.size.width {
                        if rect.origin.x > lastPosition.x && lastPosition.x > rect.origin.x - rect.size.width {
                            newRow = false
                        }
                    } else {
                        if lastRect.origin.x > position.x && position.x > lastRect.origin.x - lastRect.size.width {
                            newRow = false
                        }
                    }
                } else {
                    if rect.size.height > lastRect.size.height {
                        if rect.origin.y < lastPosition.y && lastPosition.y < rect.origin.y + rect.size.height {
                            newRow = false
                        }
                    } else {
                        if lastRect.origin.y < position.y && position.y < lastRect.origin.y + lastRect.size.height {
                            newRow = false
                        }
                    }
                }
            }
            if newRow {
                rowIdx += 1
            }
            lastRect = rect
            lastPosition = position
            
            line.index = lineCurrentIdx
            line.row = rowIdx
            lines_.append(line)
            rowCount_ = rowIdx + 1
            lineCurrentIdx += 1
            if !hasBoundingRect {
                textBoundingRect_ = rect
                hasBoundingRect = true
            } else {
                if maximumNumberOfRows == 0 || rowIdx < maximumNumberOfRows {
                    textBoundingRect_ = textBoundingRect_.union(rect)
                }
            }
        }
        
        if rowCount_ > 0 {
            if maximumNumberOfRows > 0 {
                if rowCount_ > maximumNumberOfRows {
                    needTruncation = true
                    rowCount_ = maximumNumberOfRows
                    repeat {
                        let line = lines_.last
                        if line == nil {
                            break
                        }
                        if line!.row < rowCount_ {
                            break
                        }
                        lines_.removeLast()
                    } while true
                }
            }
            let lastLine = lines_.last
            if !needTruncation && (lastLine?.range.location)! + (lastLine?.range.length)! < text!.length {
                needTruncation = true
            }
            // Give user a chance to modify the line's position.
            if (c.linePositionModifier != nil) {
                c.linePositionModifier!.modifyLines(lines_, fromText: text, in: c)
                textBoundingRect_ = CGRect.zero
                var i = 0, maxCount = lines_.count
                while i < maxCount {
                    let line = lines_[i]
                    if i == 0 {
                        textBoundingRect_ = line.bounds
                    } else {
                        textBoundingRect_ = textBoundingRect_.union(line.bounds)
                    }
                    i += 1
                }
            }
            lineRowsEdge_ = Array(repeating: RowEdge(head: 0, foot: 0), count: rowCount_)
            lineRowsIndex_ = Array(repeating: 0, count: rowCount_)
            
            var lastRowIdx: Int = -1
            var lastHead: CGFloat = 0
            var lastFoot: CGFloat = 0
            
            var i = 0, maxCount = lines_.count
            while i < maxCount {
                let line = lines_[i]
                let rect = line.bounds
                if line.row != lastRowIdx {
                    if lastRowIdx >= 0 {
                        lineRowsEdge_[lastRowIdx] = RowEdge(head: lastHead, foot: lastFoot)
                    }
                    lastRowIdx = line.row
                    lineRowsIndex_[lastRowIdx] = i
                    if isVerticalForm {
                        lastHead = rect.origin.x + rect.size.width
                        lastFoot = lastHead - rect.size.width
                    } else {
                        lastHead = rect.origin.y
                        lastFoot = lastHead + rect.size.height
                    }
                } else {
                    if isVerticalForm {
                        lastHead = max(lastHead, rect.origin.x + rect.size.width)
                        lastFoot = min(lastFoot, rect.origin.x)
                    } else {
                        lastHead = min(lastHead, rect.origin.y)
                        lastFoot = max(lastFoot, rect.origin.y + rect.size.height)
                    }
                }
                i += 1
            }
            
            lineRowsEdge_[lastRowIdx] = RowEdge(head: lastHead, foot: lastFoot)
            
            for i in 1..<rowCount_ {
                let v0: RowEdge = lineRowsEdge_[i - 1]
                let v1: RowEdge = lineRowsEdge_[i]
                let tmp = (v0.foot + v1.head) * 0.5
                lineRowsEdge_[i].head = tmp
                lineRowsEdge_[i - 1].foot = tmp
            }
        }
        
        func computeBoundingSize(for baseRect: CGRect) -> CGSize {
            var rect: CGRect = baseRect
            if (c.path != nil) {
                if c.pathLineWidth > 0 {
                    let inset: CGFloat = c.pathLineWidth / 2
                    rect = rect.insetBy(dx: -inset, dy: -inset)
                }
            } else {
                rect = rect.inset(by: TextUtilities.textUIEdgeInsetsInvert(c.insets))
            }
            rect = rect.standardized
            var size: CGSize = rect.size
            if c.isVerticalForm {
                size.width += c.size.width - (rect.origin.x + rect.size.width)
            } else {
                size.width += rect.origin.x
            }
            size.height += rect.origin.y
            if size.width < 0 {
                size.width = 0
            }
            if size.height < 0 {
                size.height = 0
            }
            size.width = ceil(size.width)
            size.height = ceil(size.height)
            return size
        }

        textBoundingSize_ = computeBoundingSize(for: textBoundingRect_)
        
        var visibleRange_ = TextUtilities.textNSRange(from: CTFrameGetVisibleStringRange(ctFrame))
        
        if needTruncation {
            let lastLine = lines_.last!
            let lastRange = lastLine.range
            visibleRange_.length = lastRange.location + lastRange.length - visibleRange_.location
            
            // create truncated line
            if c.truncationType != TextTruncationType.none {
                var truncationTokenLine: CTLine? = nil
                var ctTruncationToken: NSAttributedString? = nil
                if (c.truncationToken != nil) {
                    truncationToken = c.truncationToken
                    ctTruncationToken = sanitizeForCoreText(truncationToken!)
                    truncationTokenLine = CTLineCreateWithAttributedString(ctTruncationToken! as CFAttributedString)
                } else {
                    let runs = CTLineGetGlyphRuns(lastLine.ctLine!)
                    let runCount: Int = CFArrayGetCount(runs)
                    var attrs: [NSAttributedString.Key : Any]? = nil
                    if runCount > 0 {
                        let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, runCount - 1), to: CTRun.self)
                        attrs = CTRunGetAttributes(run) as? [NSAttributedString.Key : Any]
                        attrs = attrs != nil ? attrs : [NSAttributedString.Key : Any]()
                        
                        for k in NSMutableAttributedString._bs_allDiscontinuousAttributeKeys() {
                            attrs!.removeValue(forKey: k)
                        }
                        attrs!.removeValue(forKey: NSAttributedString.Key(rawValue: BSTextAttachmentIndexAttributeName))
                        
                        var font = (attrs?[kCTFontAttributeName as NSAttributedString.Key] as! CTFont?)
                        let fontSize: CGFloat = font != nil ? CTFontGetSize(font!) : 12.0
                        let uiFont = UIFont.systemFont(ofSize: fontSize * 0.9)
                        font = CTFontCreateWithName((uiFont.fontName as CFString?)!, uiFont.pointSize, nil)
                        if font != nil {
                            attrs![kCTFontAttributeName as NSAttributedString.Key] = font
                        }
                        let color = (attrs?[kCTForegroundColorAttributeName as NSAttributedString.Key] as! CGColor?)
                        if let c = color, CFGetTypeID(c) == CGColor.typeID, c.alpha == 0 {
                            // ignore clear color
                            attrs?.removeValue(forKey: kCTForegroundColorAttributeName as NSAttributedString.Key)
                        }
                        if attrs == nil {
                            attrs = [NSAttributedString.Key : Any]()
                        }
                    }
                    truncationToken = NSAttributedString(string: TextAttribute.textTruncationToken, attributes: attrs)
                    ctTruncationToken = truncationToken
                    truncationTokenLine = CTLineCreateWithAttributedString(ctTruncationToken! as CFAttributedString)
                }
                
                if (truncationTokenLine != nil) {
                    var type: CTLineTruncationType = .end
                    if c.truncationType == TextTruncationType.start {
                        type = .start
                    } else if c.truncationType == TextTruncationType.middle {
                        type = .middle
                    }
                    if let lastLineText = ctText.attributedSubstring(from: lastLine.range).mutableCopy() as? NSMutableAttributedString,
                       let ctToken = ctTruncationToken {
                        // Trim trailing line break characters before inserting the truncation token.
                        let tailBreakLen = TextUtilities.textLinebreakTailLength(lastLineText.string)
                        if tailBreakLen > 0 && tailBreakLen <= lastLineText.length {
                            lastLineText.deleteCharacters(in: NSRange(location: lastLineText.length - tailBreakLen, length: tailBreakLen))
                        }
                        switch c.truncationType {
                        case .start:
                            lastLineText.insert(ctToken, at: 0)
                        case .middle:
                            if lastLineText.length > 0 {
                                let mid = lastLineText.length / 2
                                let seqRange = (lastLineText.string as NSString).rangeOfComposedCharacterSequence(at: min(mid, lastLineText.length - 1))
                                lastLineText.insert(ctToken, at: seqRange.location)
                            } else {
                                lastLineText.append(ctToken)
                            }
                        default:
                            lastLineText.append(ctToken)
                        }
                        let ctLastLineExtend = CTLineCreateWithAttributedString(lastLineText as CFAttributedString)
                        
                        var truncatedWidth: CGFloat = lastLine.width > 0
                            ? lastLine.width
                            : (isVerticalForm ? cgPathBox.size.height : cgPathBox.size.width)
                        var cgPathRect = CGRect.zero
                        if cgPath.isRect(&cgPathRect) {
                            if isVerticalForm {
                                truncatedWidth = cgPathRect.size.height
                            } else {
                                truncatedWidth = cgPathRect.size.width
                            }
                        }
                        
                        if let ctTruncatedLine = CTLineCreateTruncatedLine(ctLastLineExtend, Double(truncatedWidth), type, truncationTokenLine) {
                            truncatedLine_ = TextLine.lineWith(ctLine: ctTruncatedLine, position: lastLine.position, vertical: isVerticalForm, attachments: attachmentTable.isEmpty ? nil : attachmentTable)
                            truncatedLine_?.index = lastLine.index
                            truncatedLine_?.row = lastLine.row
                            if let tBounds = truncatedLine_?.bounds, !textBoundingRect_.contains(tBounds) {
                                textBoundingRect_ = hasBoundingRect ? textBoundingRect_.union(tBounds) : tBounds
                                hasBoundingRect = true
                                textBoundingSize_ = computeBoundingSize(for: textBoundingRect_)
                            }
                        }
                    }
                }
            }
        }
        
        if (isVerticalForm) {
            let rotateCharset = TextUtilities.textVerticalFormRotateCharacterSet
            let rotateMoveCharset = TextUtilities.textVerticalFormRotateAndMoveCharacterSet
            let lineBlock: ((TextLine?) -> Void) = { line in
                guard let l = line, let ctl = l.ctLine else {
                    return
                }
                let runs = CTLineGetGlyphRuns(ctl)
                let runCount: Int = CFArrayGetCount(runs)
                if runCount == 0 {
                    return
                }
                line!.verticalRotateRange = [[TextRunGlyphRange]]()
                for i in 0..<runCount {
                    let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, i), to: CTRun.self)
                    var runRanges = [TextRunGlyphRange]()
                    let glyphCount: Int = CTRunGetGlyphCount(run)
                    if glyphCount == 0 {
                        continue
                    }
                    
                    let runStrIdx = UnsafeMutablePointer<CFIndex>.allocate(capacity: (glyphCount + 1))
                    CTRunGetStringIndices(run, CFRangeMake(0, 0), runStrIdx)
                    let runStrRange: CFRange = CTRunGetStringRange(run)
                    runStrIdx[glyphCount] = runStrRange.location + runStrRange.length
                    
                    let runAttrs = CTRunGetAttributes(run) as! [String: AnyObject]
                    let font = runAttrs[kCTFontAttributeName as String] as! CTFont
                    let isColorGlyph: Bool = TextUtilities.textCTFontContainsColorBitmapGlyphs(font)
                    var prevIdx: Int = 0
                    var prevMode = TextRunGlyphDrawMode.horizontal
                    let layoutStr = self.text!.string
                    
                    for g in 0..<glyphCount {
                        var glyphRotate = false
                        var glyphRotateMove = false
                        let runStrLen = CFIndex(runStrIdx[g + 1] - runStrIdx[g])
                        if isColorGlyph {
                            glyphRotate = true
                        } else if runStrLen == 1 {
                            let c = (layoutStr as NSString).character(at: runStrIdx[g])
                            glyphRotate = rotateCharset.characterIsMember(c)
                            if glyphRotate {
                                glyphRotateMove = rotateMoveCharset.characterIsMember(c)
                            }
                        } else if runStrLen > 1 {
                            let nsLayoutStr = layoutStr as NSString
                            let safeRange = NSRange(location: runStrIdx[g], length: runStrLen)
                            if safeRange.location >= 0 && safeRange.location + safeRange.length <= nsLayoutStr.length {
                                let glyphStr = nsLayoutStr.substring(with: safeRange) as NSString
                                glyphRotate = glyphStr.rangeOfCharacter(from: rotateCharset as CharacterSet).location != NSNotFound
                                if glyphRotate {
                                    glyphRotateMove = glyphStr.rangeOfCharacter(from: rotateMoveCharset as CharacterSet).location != NSNotFound
                                }
                            }
                        }
                        let mode = glyphRotateMove ? TextRunGlyphDrawMode.verticalRotateMove : (glyphRotate ? TextRunGlyphDrawMode.verticalRotate : TextRunGlyphDrawMode.horizontal);
                        if g == 0 {
                            prevMode = mode
                        } else if mode != prevMode {
                            let aRange = TextRunGlyphRange.range(with: NSRange(location: prevIdx, length: g - prevIdx), drawMode: prevMode)
                            runRanges.append(aRange)
                            prevIdx = g
                            prevMode = mode
                        }
                    }
                    
                    if prevIdx < glyphCount {
                        let aRange = TextRunGlyphRange.range(with: NSRange(location: prevIdx, length: glyphCount - prevIdx), drawMode: prevMode)
                        runRanges.append(aRange)
                    }
                    runStrIdx.deallocate()
                    
                    line!.verticalRotateRange!.append(runRanges)
                }
            }
            
            for line in lines_ {
                lineBlock(line)
            }
            if (truncatedLine_ != nil) {
                lineBlock(truncatedLine_)
            }
        }

        self.needTruncation = needTruncation
        
        if visibleRange_.length > 0 {
            self.needDrawText = true
            let block: ((_ attrs: [AnyHashable : Any]?, _ range: NSRange, _ stop: UnsafeMutablePointer<ObjCBool>?) -> Void)? = { attrs, range, stop in
                if attrs?[TextAttribute.textHighlightAttributeName] != nil {
                    self.containsHighlight = true
                }
                if attrs?[TextAttribute.textBlockBorderAttributeName] != nil {
                    self.needDrawBlockBorder = true
                }
                if attrs?[TextAttribute.textBackgroundBorderAttributeName] != nil {
                    self.needDrawBackgroundBorder = true
                }
                if attrs?[TextAttribute.textShadowAttributeName] != nil || attrs?[NSAttributedString.Key.shadow] != nil {
                    self.needDrawShadow = true
                }
                if attrs?[TextAttribute.textUnderlineAttributeName] != nil {
                    self.needDrawUnderline = true
                }
                if attrs?[TextAttribute.textAttachmentAttributeName] != nil {
                    self.needDrawAttachment = true
                }
                if attrs?[TextAttribute.textInnerShadowAttributeName] != nil {
                    self.needDrawInnerShadow = true
                }
                if attrs?[TextAttribute.textStrikethroughAttributeName] != nil {
                    self.needDrawStrikethrough = true
                }
                if attrs?[TextAttribute.textBorderAttributeName] != nil {
                    self.needDrawBorder = true
                }
            }
            if let aBlock = block {
                self.text!.enumerateAttributes(in: visibleRange_, options: .longestEffectiveRangeNotRequired, using: aBlock)
            }
            if (truncatedLine_ != nil) {
                if let aBlock = block {
                    truncationToken!.enumerateAttributes(in: NSRange(location: 0, length: truncationToken!.length), options: .longestEffectiveRangeNotRequired, using: aBlock)
                }
            }
        }
        
        attachments_ = [TextAttachment]()
        attachmentRanges_ = [NSValue]()
        attachmentRects_ = [NSValue]()
        attachmentContentsSet_ = Set<AnyHashable>()
        
        let maxCount = lines_.count
        for i in 0..<maxCount {
            
            var line = lines_[i]
            if (truncatedLine_ != nil) && line.index == truncatedLine_!.index {
                line = truncatedLine_!
            }
            if line.attachments?.count ?? 0 > 0 {
                if let anAttachments = line.attachments {
                    attachments_!.append(contentsOf: anAttachments)
                }
                if let aRanges = line.attachmentRanges {
                    attachmentRanges_?.append(contentsOf: aRanges)
                }
                if let aRects = line.attachmentRects {
                    attachmentRects_?.append(contentsOf: aRects)
                }
                for attachment in line.attachments! {
                    if let aContent = attachment.content as? AnyHashable {
                        attachmentContentsSet_!.insert(aContent)
                    }
                }
            }
        }
        if attachments_!.count == 0 {
            attachmentRects_ = nil
            attachmentRanges_ = nil
            attachments_ = nil
        }
        
        self.frameSetter = ctSetter
        self.frame = ctFrame
        self.lines = lines_
        self.truncatedLine = truncatedLine_
        self.attachments = attachments_
        self.attachmentRanges = attachmentRanges_
        self.attachmentRects = attachmentRects_
        self.attachmentContentsSet = attachmentContentsSet_
        self.rowCount = rowCount_
        self.visibleRange = visibleRange_
        self.textBoundingRect = textBoundingRect_
        self.textBoundingSize = textBoundingSize_
        self.lineRowsEdge = lineRowsEdge_
        self.lineRowsIndex = lineRowsIndex_
        
        lineOrigins?.deallocate()
    }
    
    @objc(layoutWithContainers:text:)
    public class func layout(with containers: [TextContainer]?, text: NSAttributedString?) -> [TextLayout]? {
        return self.layout(with: containers, text: text, range: NSRange(location: 0, length: text?.length ?? 0))
    }
    
    @objc(layoutWithContainers:text:range:)
    public class func layout(with containers: [TextContainer]?, text: NSAttributedString?, range: NSRange) -> [TextLayout]? {
        guard let c = containers, let t = text else {
            return nil
        }
        if range.location + range.length > t.length {
            return nil
        }
        var range = range
        var layouts: [TextLayout] = []
        let maxCount = c.count
        for i in 0..<maxCount {
            let container = c[i]
            
            guard let layout = TextLayout.init(container: container, text: text, range: range) else {
                return nil
            }
            let length = range.length - layout.visibleRange.length
            if length <= 0 {
                range.length = 0
                range.location = t.length
            } else {
                range.length = length
                range.location += layout.visibleRange.length
            }
            layouts.append(layout)
        }
        return layouts
    }
    
    /// Cooperative async background layout API suitable for Swift Concurrency & feed prefetching.
    public class func layoutAsync(
        container: TextContainer,
        text: NSAttributedString,
        range: NSRange? = nil
    ) async -> TextLayout? {
        guard !Task.isCancelled else { return nil }
        guard let textCopy = text.copy() as? NSAttributedString else {
            return nil
        }
        return await layoutAsync(
            container: container,
            textBox: OSAllocatedUnfairLock(uncheckedState: textCopy),
            range: range
        )
    }

    package class func layoutAsync(
        container: TextContainer,
        textBox: OSAllocatedUnfairLock<NSAttributedString>,
        range: NSRange? = nil
    ) async -> TextLayout? {
        guard !Task.isCancelled else { return nil }
        guard let containerCopy = container.copy() as? TextContainer else {
            return nil
        }
        let resolvedRange = range ?? NSRange(location: 0, length: textBox.withLockUnchecked { $0.length })
        return await Task.detached(priority: .userInitiated) { () -> TextLayout? in
            if Task.isCancelled { return nil }
            let snapshot = textBox.withLockUnchecked { $0 }
            let layout = BSTextLayoutCache.shared.layout(
                container: containerCopy,
                text: snapshot,
                range: resolvedRange
            )
            if Task.isCancelled { return nil }
            return layout
        }.value
    }
    
    
    // MARK: - Coding
    public func encode(with aCoder: NSCoder) {
        var textData: Data? = nil
        if let aText = text {
            textData = TextArchiver.archivedData(withRootObject: aText)
        }
        aCoder.encode(textData, forKey: "text")
        aCoder.encode(container, forKey: "container")
        aCoder.encode(NSValue(range: range), forKey: "range")
    }
    
    // MARK: - NSSecureCoding
    public static var supportsSecureCoding: Bool {
        return true
    }

    required convenience public init?(coder aDecoder: NSCoder) {
        let textData = aDecoder.decodeObject(of: NSData.self, forKey: "text") as Data?
        var text: NSAttributedString? = nil
        if let aData = textData {
            text = TextUnarchiver.unarchiveObject(with: aData) as? NSAttributedString
        }
        let container = aDecoder.decodeObject(of: TextContainer.self, forKey: "container")
        let range: NSRange = aDecoder.decodeObject(of: NSValue.self, forKey: "range")?.rangeValue ?? NSRange(location: 0, length: text?.length ?? 0)
        self.init(container: container, text: text, range: range)
    }
    
    // MARK: - Copying
    public func copy(with zone: NSZone? = nil) -> Any {
        return self // readonly object
    }
    
}
