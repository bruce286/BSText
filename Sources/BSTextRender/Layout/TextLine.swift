//
//  TextLine.swift
//  BSText
//
//  Created by BlueSky on 2018/11/19.
//  Copyright © 2019 GeekBruce. All rights reserved.
//

import BSTextCore
import UIKit
import os

internal let BSTextAttachmentIndexAttributeName = "BSTextAttachmentIndex"

/**
 A range in CTRun, used for vertical form.
 */
public final class TextLine: NSObject, Sendable {

    private struct Storage {
        var firstGlyphPos: CGFloat = 0
        var index: Int = 0
        var row: Int = 0
        var verticalRotateRange: [[TextRunGlyphRange]]?
        var ctLine: CTLine?
        var range = NSRange(location: 0, length: 0)
        var vertical = false
        var bounds = CGRect.zero
        var position = CGPoint.zero
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        var lineWidth: CGFloat = 0
        var trailingWhitespaceWidth: CGFloat = 0
        var attachments: [TextAttachment]?
        var attachmentRanges: [NSValue]?
        var attachmentRects: [NSValue]?
        var attachmentTable: [TextAttachment]?
        var ctStringOffset: Int = 0
    }

    private let storage = OSAllocatedUnfairLock<Storage>(uncheckedState: Storage())

    /*/< line index */
    @objc public var index: Int {
        get { storage.withLockUnchecked { $0.index } }
        set { storage.withLockUnchecked { $0.index = newValue } }
    }

    /*/< line row */
    @objc public var row: Int {
        get { storage.withLockUnchecked { $0.row } }
        set { storage.withLockUnchecked { $0.row = newValue } }
    }

    /*/< Run rotate range */
    @objc public var verticalRotateRange: [[TextRunGlyphRange]]? {
        get { storage.withLockUnchecked { $0.verticalRotateRange } }
        set { storage.withLockUnchecked { $0.verticalRotateRange = newValue } }
    }

    /*/< CoreText line */
    @objc public private(set) var ctLine: CTLine? {
        set {
            storage.withLockUnchecked { s in
                if s.ctLine != newValue {
                    s.ctLine = newValue
                    if let line = newValue {
                        s.lineWidth = CGFloat(CTLineGetTypographicBounds(line, &s.ascent, &s.descent, &s.leading))
                        let range: CFRange = CTLineGetStringRange(line)
                        s.range = NSRange(location: range.location + s.ctStringOffset, length: range.length)
                        if CTLineGetGlyphCount(line) > 0 {
                            let runs = CTLineGetGlyphRuns(line)
                            let p = CFArrayGetValueAtIndex(runs, 0)
                            let run = unsafeBitCast(p, to: CTRun.self)
                            var pos = CGPoint.zero
                            CTRunGetPositions(run, CFRangeMake(0, 1), &pos)
                            s.firstGlyphPos = pos.x
                        } else {
                            s.firstGlyphPos = 0
                        }
                        s.trailingWhitespaceWidth = CGFloat(CTLineGetTrailingWhitespaceWidth(line))
                    } else {
                        s.trailingWhitespaceWidth = 0
                        s.firstGlyphPos = 0
                        s.leading = 0
                        s.descent = 0
                        s.ascent = 0
                        s.lineWidth = 0
                        s.range = NSRange(location: 0, length: 0)
                    }
                    Self.reloadBounds(&s)
                }
            }
        }
        get {
            storage.withLockUnchecked { $0.ctLine }
        }
    }

    /*/< string range */
    @objc public private(set) var range: NSRange {
        get { storage.withLockUnchecked { $0.range } }
        set { storage.withLockUnchecked { $0.range = newValue } }
    }

    /*/< vertical form */
    @objc public private(set) var vertical: Bool {
        get { storage.withLockUnchecked { $0.vertical } }
        set { storage.withLockUnchecked { $0.vertical = newValue } }
    }

    /*/< bounds (ascent + descent) */
    @objc public private(set) var bounds: CGRect {
        get { storage.withLockUnchecked { $0.bounds } }
        set { storage.withLockUnchecked { $0.bounds = newValue } }
    }

    /*/< bounds.size */
    @objc public var size: CGSize {
        return bounds.size
    }

    /*/< bounds.size.width */
    @objc public var width: CGFloat {
        return bounds.size.width
    }

    /*/< bounds.size.height */
    @objc public var height: CGFloat {
        return bounds.size.height
    }

    /*/< bounds.origin.y */
    @objc public var top: CGFloat {
        return bounds.minY
    }

    /*/< bounds.origin.y + bounds.size.height */
    @objc public var bottom: CGFloat {
        return bounds.maxY
    }

    /*/< bounds.origin.x */
    @objc public var left: CGFloat {
        return bounds.minX
    }

    /*/< bounds.origin.x + bounds.size.width */
    @objc public var right: CGFloat {
        return bounds.maxX
    }

    /*/< baseline position */
    @objc public var position: CGPoint {
        set {
            storage.withLockUnchecked { s in
                s.position = newValue
                Self.reloadBounds(&s)
            }
        }
        get {
            storage.withLockUnchecked { $0.position }
        }
    }

    /*/< line ascent */
    @objc public private(set) var ascent: CGFloat {
        get { storage.withLockUnchecked { $0.ascent } }
        set { storage.withLockUnchecked { $0.ascent = newValue } }
    }

    /*/< line descent */
    @objc public private(set) var descent: CGFloat {
        get { storage.withLockUnchecked { $0.descent } }
        set { storage.withLockUnchecked { $0.descent = newValue } }
    }

    /*/< line leading */
    @objc public private(set) var leading: CGFloat {
        get { storage.withLockUnchecked { $0.leading } }
        set { storage.withLockUnchecked { $0.leading = newValue } }
    }

    /*/< line width */
    @objc public private(set) var lineWidth: CGFloat {
        get { storage.withLockUnchecked { $0.lineWidth } }
        set { storage.withLockUnchecked { $0.lineWidth = newValue } }
    }

    @objc public private(set) var trailingWhitespaceWidth: CGFloat {
        get { storage.withLockUnchecked { $0.trailingWhitespaceWidth } }
        set { storage.withLockUnchecked { $0.trailingWhitespaceWidth = newValue } }
    }

    /*/< TextAttachment */
    @objc public private(set) var attachments: [TextAttachment]? {
        get { storage.withLockUnchecked { $0.attachments } }
        set { storage.withLockUnchecked { $0.attachments = newValue } }
    }

    /*/< NSRange(NSValue) */
    @objc public private(set) var attachmentRanges: [NSValue]? {
        get { storage.withLockUnchecked { $0.attachmentRanges } }
        set { storage.withLockUnchecked { $0.attachmentRanges = newValue } }
    }

    ///< CGRect(NSValue)
    @objc public private(set) var attachmentRects: [NSValue]? {
        get { storage.withLockUnchecked { $0.attachmentRects } }
        set { storage.withLockUnchecked { $0.attachmentRects = newValue } }
    }

    package var attachmentTable: [TextAttachment]? {
        get { storage.withLockUnchecked { $0.attachmentTable } }
        set { storage.withLockUnchecked { $0.attachmentTable = newValue } }
    }

    /// Global UTF-16 offset added to CoreText local indices when projected from a paragraph-incremental `BSLayoutSnapshot`.
    package var ctStringOffset: Int {
        get { storage.withLockUnchecked { $0.ctStringOffset } }
        set { storage.withLockUnchecked { $0.ctStringOffset = newValue } }
    }

    @objc(lineWithCTLine:position:vertical:)
    public class func lineWith(ctLine: CTLine, position: CGPoint, vertical isVertical: Bool) -> TextLine {
        return lineWith(ctLine: ctLine, position: position, vertical: isVertical, attachments: nil)
    }

    package class func lineWith(ctLine: CTLine, position: CGPoint, vertical isVertical: Bool, attachments: [TextAttachment]?, ctStringOffset: Int = 0) -> TextLine {
        let line = TextLine()
        line.ctStringOffset = ctStringOffset
        line.attachmentTable = attachments
        line.position = position
        line.vertical = isVertical
        line.ctLine = ctLine
        return line
    }

    public override init() {
        super.init()
    }

    private static func reloadBounds(_ s: inout Storage) {
        if s.vertical {
            s.bounds = CGRect(x: s.position.x - s.descent, y: s.position.y, width: s.ascent + s.descent, height: s.lineWidth)
            s.bounds.origin.y += s.firstGlyphPos
        } else {
            s.bounds = CGRect(x: s.position.x, y: s.position.y - s.ascent, width: s.lineWidth, height: s.ascent + s.descent)
            s.bounds.origin.x += s.firstGlyphPos
        }
        s.attachments = nil
        s.attachmentRanges = nil
        s.attachmentRects = nil
        guard let ctLine = s.ctLine else {
            return
        }
        let runs = CTLineGetGlyphRuns(ctLine)
        let runCount = CFArrayGetCount(runs)
        if runCount == 0 {
            return
        }
        var attachments_ = [TextAttachment]()
        var attachmentRanges_ = [NSValue]()
        var attachmentRects_ = [NSValue]()
        for r in 0..<runCount {
            let p = CFArrayGetValueAtIndex(runs, r)
            let run = unsafeBitCast(p, to: CTRun.self)
            let glyphCount: CFIndex = CTRunGetGlyphCount(run)
            if glyphCount == 0 {
                continue
            }
            let attrs = CTRunGetAttributes(run) as? [AnyHashable : Any]
            var resolvedAttachment = attrs?[TextAttribute.textAttachmentAttributeName] as? TextAttachment
            if resolvedAttachment == nil,
               let indexNum = attrs?[BSTextAttachmentIndexAttributeName] as? NSNumber,
               let table = s.attachmentTable {
                let idx = indexNum.intValue
                if idx >= 0 && idx < table.count {
                    resolvedAttachment = table[idx]
                }
            }
            if let attachment = resolvedAttachment {
                var runPosition = CGPoint.zero
                CTRunGetPositions(run, CFRangeMake(0, 1), &runPosition)
                var ascent: CGFloat = 0
                var descent: CGFloat = 0
                var leading: CGFloat = 0
                var runWidth: CGFloat = 0
                var runTypoBounds = CGRect.zero
                runWidth = CGFloat(CTRunGetTypographicBounds(run, CFRangeMake(0, 0), &ascent, &descent, &leading))

                if s.vertical {
                    (runPosition.x, runPosition.y) = (runPosition.y, runPosition.x)
                    runPosition.y = s.position.y + runPosition.y
                    runTypoBounds = CGRect(x: s.position.x + runPosition.x - descent, y: runPosition.y, width: ascent + descent, height: runWidth)
                } else {
                    runPosition.x += s.position.x
                    runPosition.y = s.position.y - runPosition.y
                    runTypoBounds = CGRect(x: runPosition.x, y: runPosition.y - ascent, width: runWidth, height: ascent + descent)
                }
                let cfRange: CFRange = CTRunGetStringRange(run)
                let runRange = NSRange(location: cfRange.location + s.ctStringOffset, length: cfRange.length)

                attachments_.append(attachment)
                attachmentRanges_.append(NSValue(range: runRange))
                attachmentRects_.append(NSValue(cgRect: runTypoBounds))
            }
        }
        s.attachments = attachments_.count > 0 ? attachments_ : nil
        s.attachmentRanges = attachmentRanges_.count > 0 ? attachmentRanges_ : nil
        s.attachmentRects = attachmentRects_.count > 0 ? attachmentRects_ : nil
    }

    public override var description: String {
        let s = storage.withLockUnchecked { ($0.row, $0.range, $0.position, $0.bounds) }
        var desc = ""
        desc += String(format: "<TextLine: %p> row: %zd range: %tu, %tu", self, s.0, s.1.location, s.1.length)
        desc += " position:\(NSCoder.string(for: s.2))"
        desc += " bounds:\(NSCoder.string(for: s.3))"
        return desc
    }
}

@objc public enum TextRunGlyphDrawMode : Int {
    /// No rotate.
    case horizontal = 0
    /// Rotate vertical for single glyph.
    case verticalRotate = 1
    /// Rotate vertical for single glyph, and move the glyph to a better position,
    /// such as fullwidth punctuation.
    case verticalRotateMove = 2
}

/**
 A range in CTRun, used for vertical form.
 */
public class TextRunGlyphRange: NSObject {
    
    @objc public var glyphRangeInRun = NSRange(location: 0, length: 0)
    @objc public var drawMode = TextRunGlyphDrawMode.horizontal
    
    @objc(rangeWithRange:drawMode:)
    public class func range(with range: NSRange, drawMode mode: TextRunGlyphDrawMode) -> TextRunGlyphRange {
        
        let one = TextRunGlyphRange()
        one.glyphRangeInRun = range
        one.drawMode = mode
        
        return one
    }
}
