//
//  TextLayout+Geometry.swift
//  BSText
//
//  Geometry, hit-testing, range, and cursor queries for `TextLayout`.
//

import BSTextCore
import UIKit

@MainActor
extension TextLayout {

    // MARK: - Query
    /**
     Get the row index with 'edge' distance.
     
     @param edge  The distance from edge to the point.
     If vertical form, the edge is left edge, otherwise the edge is top edge.
     
     @return Returns NSNotFound if there's no row at the point.
     */
    private func _rowIndex(for edge: CGFloat) -> Int {
        if rowCount == 0 {
            return NSNotFound
        }
        let isVertical = container.isVerticalForm
        var lo: Int = 0, hi: Int = rowCount - 1, mid: Int = 0
        var rowIdx: Int = NSNotFound
        while lo <= hi {
            mid = (lo + hi) / 2
            let oneEdge = lineRowsEdge[mid]
            if (isVertical ? (oneEdge.foot <= edge && edge <= oneEdge.head) : (oneEdge.head <= edge && edge <= oneEdge.foot)) {
                rowIdx = mid
                break
            }
            if (isVertical ? (edge > oneEdge.head) : (edge < oneEdge.head)) {
                if mid == 0 {
                    break
                }
                hi = mid - 1
            } else {
                lo = mid + 1
            }
        }
        return rowIdx
    }
    
    /**
     Get the closest row index with 'edge' distance.
     
     @param edge  The distance from edge to the point.
     If vertical form, the edge is left edge, otherwise the edge is top edge.
     
     @return Returns NSNotFound if there's no line.
     */
    private func _closestRowIndex(forEdge edge: CGFloat) -> Int {
        if rowCount == 0 {
            return NSNotFound
        }
        var rowIdx = _rowIndex(for: edge)
        if rowIdx == NSNotFound {
            if container.isVerticalForm {
                if edge > lineRowsEdge[0].head {
                    rowIdx = 0
                } else if edge < lineRowsEdge[rowCount - 1].foot {
                    rowIdx = rowCount - 1
                }
            } else {
                if edge < lineRowsEdge[0].head {
                    rowIdx = 0
                } else if edge > lineRowsEdge[rowCount - 1].foot {
                    rowIdx = rowCount - 1
                }
            }
        }
        return rowIdx
    }
    
    /**
     Get a CTRun from a line position.
     
     @param line     The text line.
     @param position The position in the whole text.
     
     @return Returns NULL if not found (no CTRun at the position).
     */
    private func _run(for line: TextLine?, position: TextPosition?) -> CTRun? {
        if line == nil || position == nil {
            return nil
        }
        let runs = CTLineGetGlyphRuns((line?.ctLine)!)
        var i = 0, max = CFArrayGetCount(runs)
        let ctOffset = line?.ctStringOffset ?? 0
        while i < max {
            let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, i), to: CTRun.self)
            let localRange: CFRange = CTRunGetStringRange(run)
            let range = CFRange(location: localRange.location + ctOffset, length: localRange.length)
            if position?.affinity == TextAffinity.backward {
                if range.location < position?.offset ?? 0 && position?.offset ?? 0 <= range.location + range.length {
                    return run
                }
            } else {
                if range.location <= position?.offset ?? 0 && position?.offset ?? 0 < range.location + range.length {
                    return run
                }
            }
            i += 1
        }
        return nil
    }
    
    /**
     Whether the position is inside a composed character sequence.
     
     @param line     The text line.
     @param position Text text position in whole text.
     @param block    The block to be executed before returns YES.
     left:  left X offset
     right: right X offset
     prev:  left position
     next:  right position
     */
    @discardableResult
    private func _insideComposedCharacterSequences(_ line: TextLine?, position: Int, block: @escaping (_ `left`: CGFloat, _ `right`: CGFloat, _ prev: Int, _ next: Int) -> Void) -> Bool {
        
        guard let range = line?.range else {
            return false
        }
        if range.length == 0 {
            return false
        }
        var inside = false
        var _prev: Int = 0
        var _next: Int = 0
        
        guard let s = text?.string, let r = Range(range, in: s) else {
            return false
        }
        s.enumerateSubstrings(in: r, options: NSString.EnumerationOptions.byComposedCharacterSequences, { substring, substringRange, enclosingRange, stop in
            let tmpr = NSRange(substringRange, in: s)
            let prev = tmpr.location
            let next = tmpr.location + tmpr.length
            if prev == position || next == position {
                stop = true
            }
            if prev < position && position < next {
                inside = true
                _prev = prev
                _next = next
                stop = true
            }
        })
        if inside {
            let `left` = offset(for: _prev, lineIndex: line!.index)
            let `right` = offset(for: _next, lineIndex: line!.index)
            block(`left`, `right`, _prev, _next)
        }
        return inside
    }
    
    /**
     Whether the position is inside an emoji (such as National Flag Emoji).
     
     @param line     The text line.
     @param position Text text position in whole text.
     @param block    Yhe block to be executed before returns YES.
     left:  emoji's left X offset
     right: emoji's right X offset
     prev:  emoji's left position
     next:  emoji's right position
     */
    @discardableResult
    private func _insideEmoji(_ line: TextLine?, position: Int, block: @escaping (_ `left`: CGFloat, _ `right`: CGFloat, _ prev: Int, _ next: Int) -> Void) -> Bool {
        
        if line == nil {
            return false
        }
        if let nsText = text?.string as NSString?, position > 0, position < nsText.length {
            let seqRange = nsText.rangeOfComposedCharacterSequence(at: position)
            if seqRange.location < position && position < seqRange.location + seqRange.length {
                let seqStr = nsText.substring(with: seqRange)
                let containsEmojiSequenceScalar = seqStr.unicodeScalars.contains { scalar in
                    let v = scalar.value
                    return v == 0x200D // ZWJ
                        || v == 0x20E3 // combining enclosing keycap
                        || v == 0xFE0E || v == 0xFE0F // variation selectors
                        || (0x1F1E6...0x1F1FF).contains(v) // regional indicators
                        || (0x1F3FB...0x1F3FF).contains(v) // skin tone modifiers
                        || (0x1F300...0x1FAFF).contains(v) // pictographs / emoji
                        || (0x2600...0x27BF).contains(v)
                }
                if containsEmojiSequenceScalar {
                    let prev = seqRange.location
                    let next = seqRange.location + seqRange.length
                    let leftOffset = offset(for: prev, lineIndex: line!.index)
                    let rightOffset = offset(for: next, lineIndex: line!.index)
                    if leftOffset != CGFloat.greatestFiniteMagnitude && rightOffset != CGFloat.greatestFiniteMagnitude {
                        block(min(leftOffset, rightOffset), max(leftOffset, rightOffset), prev, next)
                        return true
                    }
                }
            }
        }
        let runs = CTLineGetGlyphRuns(line!.ctLine!)
        let rMax = CFArrayGetCount(runs)
        let ctOffset = line?.ctStringOffset ?? 0
        for r in 0..<rMax {
            let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
            let glyphCount = CTRunGetGlyphCount(run)
            if glyphCount == 0 {
                continue
            }
            let localRange: CFRange = CTRunGetStringRange(run)
            let range = CFRange(location: localRange.location + ctOffset, length: localRange.length)
            if range.length <= 1 {
                continue
            }
            if position <= range.location || position >= range.location + range.length {
                continue
            }
            let attrs = CTRunGetAttributes(run) as! [String: AnyObject]
            
            let font = attrs[kCTFontAttributeName as String] as! CTFont
            if !TextUtilities.textCTFontContainsColorBitmapGlyphs(font) {
                continue
            }
            // Here's Emoji runs (larger than 1 unichar), and position is inside the range.
            let indices = UnsafeMutablePointer<CFIndex>.allocate(capacity: glyphCount)
            CTRunGetStringIndices(run, CFRangeMake(0, glyphCount), indices)
            for g in 0..<glyphCount {
                let prev: CFIndex = indices[g] + ctOffset
                let next: CFIndex = g + 1 < glyphCount ? (indices[g + 1] + ctOffset) : range.location + range.length
                if position == prev {
                    break // Emoji edge
                }
                if prev < position && position < next {
                    // inside an emoji (such as National Flag Emoji)
                    var pos = CGPoint.zero
                    var adv = CGSize.zero
                    CTRunGetPositions(run, CFRangeMake(g, 1), &pos)
                    CTRunGetAdvances(run, CFRangeMake(g, 1), &adv)
                    let baseX = line?.position.x ?? 0
                    block(baseX + pos.x, baseX + pos.x + adv.width, prev, next)
                    indices.deallocate()
                    return true
                }
            }
            indices.deallocate()
        }
        return false
    }
    
    /**
     Whether the write direction is RTL at the specified point
     
     @param line  The text line
     @param point The point in layout.
     
     @return YES if RTL.
     */
    private func _isRightToLeft(in line: TextLine?, at point: CGPoint) -> Bool {
        if line == nil {
            return false
        }
        // get write direction
        var RTL = false
        let runs = CTLineGetGlyphRuns(line!.ctLine!)
        var r = 0, max = CFArrayGetCount(runs)
        while r < max {
            let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
            var glyphPosition = CGPoint.zero
            CTRunGetPositions(run, CFRangeMake(0, 1), &glyphPosition)
            if container.isVerticalForm {
                var runX: CGFloat = glyphPosition.x
                runX += line?.position.y ?? 0
                let runWidth = CGFloat(CTRunGetTypographicBounds(run, CFRangeMake(0, 0), nil, nil, nil))
                if runX <= point.y && point.y <= runX + runWidth {
                    if CTRunGetStatus(run).rawValue & CTRunStatus.rightToLeft.rawValue != 0 {
                        RTL = true
                    }
                    break
                }
            } else {
                var runX: CGFloat = glyphPosition.x
                runX += line?.position.x ?? 0
                let runWidth = CGFloat(CTRunGetTypographicBounds(run, CFRangeMake(0, 0), nil, nil, nil))
                if runX <= point.x && point.x <= runX + runWidth {
                    if CTRunGetStatus(run).rawValue & CTRunStatus.rightToLeft.rawValue != 0 {
                        RTL = true
                    }
                    break
                }
            }
            r += 1
        }
        return RTL
    }
    
    /**
     Correct the range's edge.
     */
    private func _correctedRange(withEdge range: TextRange) -> TextRange? {
        var range = range
        let visibleRange = self.visibleRange
        var start = range.start
        var end = range.end
        if start.offset == visibleRange.location && start.affinity == TextAffinity.backward {
            start = TextPosition.position(with: start.offset, affinity: TextAffinity.forward)
        }
        if end.offset == visibleRange.location + visibleRange.length && end.affinity == TextAffinity.forward {
            end = TextPosition.position(with: end.offset, affinity: TextAffinity.backward)
        }
        if start != range.start || end != range.end {
            range = TextRange.range(with: start, end: end)
        }
        return range
    }

    
    // MARK: - Query information from text layout
    
    ///=============================================================================
    /// @name Query information from text layout
    ///=============================================================================
    
    /**
     The first line index for row.
     
     @param row  A row index.
     @return The line index, or NSNotFound if not found.
     */
    @objc(lineIndexForRow:)
    public func lineIndex(for row: Int) -> Int {
        if row >= rowCount {
            return NSNotFound
        }
        return lineRowsIndex[row]
    }
    
    /**
     The number of lines for row.
     
     @param row  A row index.
     @return The number of lines, or NSNotFound when an error occurs.
     */
    @objc(lineCountForRow:)
    public func lineCount(for row: Int) -> Int {
        if (row >= self.rowCount) { return NSNotFound }
        if (row == self.rowCount - 1) {
            return self.lines.count - lineRowsIndex[row]
        } else {
            return lineRowsIndex[row + 1] - lineRowsIndex[row]
        }
    }
    
    /**
     The row index for line.
     
     @param line A row index.
     
     @return The row index, or NSNotFound if not found.
     */
    public func rowIndex(for line: Int) -> Int {
        if line >= lines.count {
            return NSNotFound
        }
        return lines[line].row
    }
    
    /**
     The line index for a specified point.
     
     @discussion It returns NSNotFound if there's no text at the point.
     
     @param point  A point in the container.
     @return The line index, or NSNotFound if not found.
     */
    @objc(lineIndexForPoint:)
    public func lineIndex(for point: CGPoint) -> Int {
        if lines.count == 0 || rowCount == 0 {
            return NSNotFound
        }
        let rowIdx: Int = _rowIndex(for: container.isVerticalForm ? point.x : point.y)
        if rowIdx == NSNotFound {
            return NSNotFound
        }
        let lineIdx0: Int = lineRowsIndex[rowIdx]
        let lineIdx1: Int = (rowIdx == (rowCount - 1)) ? (lines.count - 1) : (lineRowsIndex[rowIdx + 1] - 1)
        for i in lineIdx0...lineIdx1 {
            let bounds = lines[i].bounds
            if bounds.contains(point) {
                return i
            }
        }
        return NSNotFound
    }
    
    /**
     The line index closest to a specified point.
     
     @param point  A point in the container.
     @return The line index, or NSNotFound if no line exist in layout.
     */
    @objc(closestLineIndexForPoint:)
    public func closestLineIndex(for point: CGPoint) -> Int {
        let isVertical = container.isVerticalForm
        if lines.count == 0 || rowCount == 0 {
            return NSNotFound
        }
        let rowIdx: Int = _closestRowIndex(forEdge: isVertical ? point.x : point.y)
        if rowIdx == NSNotFound {
            return NSNotFound
        }
        let lineIdx0: Int = lineRowsIndex[rowIdx]
        let lineIdx1: Int = (rowIdx == rowCount - 1) ? (lines.count - 1) : (lineRowsIndex[rowIdx + 1] - 1)
        if lineIdx0 == lineIdx1 {
            return lineIdx0
        }
        var minDistance: CGFloat = CGFloat.greatestFiniteMagnitude
        var minIndex: Int = lineIdx0
        for i in lineIdx0...lineIdx1 {
            let bounds = lines[i].bounds
            if isVertical {
                if bounds.origin.y <= point.y && point.y <= bounds.origin.y + bounds.size.height {
                    return i
                }
                var distance: CGFloat = 0
                if point.y < bounds.origin.y {
                    distance = bounds.origin.y - point.y
                } else {
                    distance = point.y - (bounds.origin.y + bounds.size.height)
                }
                if distance < minDistance {
                    minDistance = distance
                    minIndex = i
                }
            } else {
                if bounds.origin.x <= point.x && point.x <= bounds.origin.x + bounds.size.width {
                    return i
                }
                var distance: CGFloat = 0
                if point.x < bounds.origin.x {
                    distance = bounds.origin.x - point.x
                } else {
                    distance = point.x - (bounds.origin.x + bounds.size.width)
                }
                if distance < minDistance {
                    minDistance = distance
                    minIndex = i
                }
            }
        }
        return minIndex
    }
    
    /**
     The offset in container for a text position in a specified line.
     
     @discussion The offset is the text position's baseline point.x.
     If the container is vertical form, the offset is the baseline point.y;
     
     @param textPosition   The text position in string.
     @param lineIndex  The line index.
     @return The offset in container, or CGFloat.greatestFiniteMagnitude if not found.
     */
    @objc(offsetForTextPosition:lineIndex:)
    public func offset(for textPosition: Int, lineIndex: Int) -> CGFloat {
        if lineIndex >= lines.count {
            return CGFloat.greatestFiniteMagnitude
        }
        let position = textPosition
        let line = lines[lineIndex]
        let ctOffset = line.ctStringOffset
        let localRange: CFRange = CTLineGetStringRange(line.ctLine!)
        let range = CFRange(location: localRange.location + ctOffset, length: localRange.length)
        if position < range.location || position > range.location + range.length {
            return CGFloat.greatestFiniteMagnitude
        }
        let offset: CGFloat = CTLineGetOffsetForStringIndex(line.ctLine!, position - ctOffset, nil)
        return container.isVerticalForm ? (offset + line.position.y) : (offset + line.position.x)
    }
    
    /**
     The text position for a point in a specified line.
     
     @discussion This method just call CTLineGetStringIndexForPosition() and does
     NOT consider the emoji, line break character, binding text...
     
     @param point      A point in the container.
     @param lineIndex  The line index.
     @return The text position, or NSNotFound if not found.
     */
    @objc(textPositionForPoint:lineIndex:)
    public func textPosition(for point: CGPoint, lineIndex: Int) -> Int {
        if lineIndex >= lines.count {
            return NSNotFound
        }
        var point = point
        let line = lines[lineIndex]
        if container.isVerticalForm {
            point.x = point.y - line.position.y
            point.y = 0
        } else {
            point.x -= line.position.x
            point.y = 0
        }
        let localIdx: CFIndex = CTLineGetStringIndexForPosition(line.ctLine!, point)
        if localIdx == kCFNotFound {
            return NSNotFound
        }
        let ctOffset = line.ctStringOffset
        var idx: CFIndex = localIdx + ctOffset
        
        /*
         If the emoji contains one or more variant form (such as ☔️ "\u2614\uFE0F")
         and the font size is smaller than 379/15, then each variant form ("\uFE0F")
         will rendered as a single blank glyph behind the emoji glyph. Maybe it's a
         bug in CoreText? Seems iOS8.3 fixes this problem.
         
         If the point hit the blank glyph, the CTLineGetStringIndexForPosition()
         returns the position before the emoji glyph, but it should returns the
         position after the emoji and variant form.
         
         Here's a workaround.
         */
        let runs = CTLineGetGlyphRuns(line.ctLine!)
        var r = 0, max = CFArrayGetCount(runs)
        while r < max {
            let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
            let localRange: CFRange = CTRunGetStringRange(run)
            let range = CFRange(location: localRange.location + ctOffset, length: localRange.length)
            if range.location <= idx && idx < range.location + range.length {
                let glyphCount: Int = CTRunGetGlyphCount(run)
                if glyphCount == 0 {
                    break
                }
                let attrs = CTRunGetAttributes(run) as! [String: AnyObject]
                let font = attrs[kCTFontAttributeName as String] as! CTFont
                if !TextUtilities.textCTFontContainsColorBitmapGlyphs(font) {
                    break
                }
                let indices = UnsafeMutablePointer<CFIndex>.allocate(capacity: glyphCount)
                let positions = UnsafeMutablePointer<CGPoint>.allocate(capacity: glyphCount)
                CTRunGetStringIndices(run, CFRangeMake(0, glyphCount), indices)
                CTRunGetPositions(run, CFRangeMake(0, glyphCount), positions)
                for g in 0..<glyphCount {
                    let gIdx: Int = indices[g] + ctOffset
                    if gIdx == idx && g + 1 < glyphCount {
                        let `right`: CGFloat = positions[g + 1].x
                        if point.x < `right` {
                            break
                        }
                        let baseNext: Int = indices[g + 1] + ctOffset
                        var next: Int = baseNext
                        repeat {
                            if next == range.location + range.length {
                                break
                            }
                            let c = (text!.string as NSString).character(at: next)
                            if (c == 0xfe0e || c == 0xfe0f) {
                                // unicode variant form for emoji style
                                next += 1
                            } else {
                                break
                            }
                        } while true
                        if next != baseNext {
                            idx = next
                        }
                        break
                    }
                }
                indices.deallocate()
                positions.deallocate()
                break
            }
            r += 1
        }
        return idx
    }
    
    /**
     The closest text position to a specified point.
     
     @discussion This method takes into account the restrict of emoji, line break
     character, binding text and text affinity.
     
     @param point  A point in the container.
     @return A text position, or nil if not found.
     */
    @objc(closestPositionToPoint:)
    public func closestPosition(to point: CGPoint) -> TextPosition? {
        let isVertical: Bool = container.isVerticalForm
        var point = point
        // When call CTLineGetStringIndexForPosition() on ligature such as 'fi',
        // and the point `hit` the glyph's left edge, it may get the ligature inside offset.
        // I don't know why, maybe it's a bug of CoreText. Try to avoid it.
        if isVertical {
            point.y += 0.00001234
        } else {
            point.x += 0.00001234
        }
        var lineIndex: Int = closestLineIndex(for: point)
        if lineIndex == NSNotFound {
            return nil
        }
        var line: TextLine? = lines[lineIndex]
        var position: Int = textPosition(for: point, lineIndex: lineIndex)
        if position == NSNotFound {
            position = line?.range.location ?? 0
        }
        if position <= visibleRange.location {
            return TextPosition.position(with: visibleRange.location, affinity: TextAffinity.forward)
        } else if position >= visibleRange.location + visibleRange.length {
            return TextPosition.position(with: visibleRange.location + visibleRange.length, affinity: TextAffinity.backward)
        }
        var finalAffinity = TextAffinity.forward
        var finalAffinityDetected = false
        // binding range
        var bindingRange = NSRange(location: 0, length: 0)
        let binding = text!.attribute(NSAttributedString.Key(rawValue: TextAttribute.textBindingAttributeName), at: position, longestEffectiveRange: &bindingRange, in: NSRange(location: 0, length: text!.length))
        
        if let _ = binding, bindingRange.length > 0 {
            let headLineIdx: Int = self.lineIndex(for: TextPosition.position(with: bindingRange.location))
            let tailLineIdx: Int = self.lineIndex(for: TextPosition.position(with: bindingRange.location + bindingRange.length, affinity: TextAffinity.backward))
            if headLineIdx == lineIndex && lineIndex == tailLineIdx {
                // all in same line
                let `left` = offset(for: bindingRange.location, lineIndex: lineIndex)
                let `right` = offset(for: bindingRange.location + bindingRange.length, lineIndex: lineIndex)
                if `left` != CGFloat.greatestFiniteMagnitude && `right` != CGFloat.greatestFiniteMagnitude {
                    if container.isVerticalForm {
                        if abs(Float(point.y - `left`)) < abs(Float(point.y - `right`)) {
                            position = bindingRange.location
                            finalAffinity = TextAffinity.forward
                        } else {
                            position = bindingRange.location + bindingRange.length
                            finalAffinity = TextAffinity.backward
                        }
                    } else {
                        if abs(Float(point.x - `left`)) < abs(Float(point.x - `right`)) {
                            position = bindingRange.location
                            finalAffinity = TextAffinity.forward
                        } else {
                            position = bindingRange.location + bindingRange.length
                            finalAffinity = TextAffinity.backward
                        }
                    }
                } else if `left` != CGFloat.greatestFiniteMagnitude {
                    position = bindingRange.location
                    finalAffinity = TextAffinity.forward
                } else if `right` != CGFloat.greatestFiniteMagnitude {
                    position = bindingRange.location + bindingRange.length
                    finalAffinity = TextAffinity.backward
                }
                finalAffinityDetected = true
            } else if headLineIdx == lineIndex {
                let `left`: CGFloat = offset(for: bindingRange.location, lineIndex: lineIndex)
                if `left` != CGFloat.greatestFiniteMagnitude {
                    position = bindingRange.location
                    finalAffinity = TextAffinity.forward
                    finalAffinityDetected = true
                }
            } else if tailLineIdx == lineIndex {
                let `right`: CGFloat = offset(for: bindingRange.location + bindingRange.length, lineIndex: lineIndex)
                if `right` != CGFloat.greatestFiniteMagnitude {
                    position = bindingRange.location + bindingRange.length
                    finalAffinity = TextAffinity.backward
                    finalAffinityDetected = true
                }
            } else {
                var onLeft = false
                var onRight = false
                if headLineIdx != NSNotFound && tailLineIdx != NSNotFound {
                    if abs(headLineIdx - lineIndex) < abs(tailLineIdx - lineIndex) {
                        onLeft = true
                    } else {
                        onRight = true
                    }
                } else if headLineIdx != NSNotFound {
                    onLeft = true
                } else if tailLineIdx != NSNotFound {
                    onRight = true
                }
                if onLeft {
                    let `left` = offset(for: bindingRange.location, lineIndex: headLineIdx)
                    if `left` != CGFloat.greatestFiniteMagnitude {
                        lineIndex = headLineIdx
                        line = lines[headLineIdx]
                        position = bindingRange.location
                        finalAffinity = TextAffinity.forward
                        finalAffinityDetected = true
                    }
                } else if onRight {
                    let `right` = offset(for: bindingRange.location + bindingRange.length, lineIndex: tailLineIdx)
                    if `right` != CGFloat.greatestFiniteMagnitude {
                        lineIndex = tailLineIdx
                        line = lines[tailLineIdx]
                        position = bindingRange.location + bindingRange.length
                        finalAffinity = TextAffinity.backward
                        finalAffinityDetected = true
                    }
                }
            }
        }
        
        // empty line
        if line!.range.length == 0 {
            let behind: Bool = lines.count > 1 && lineIndex == lines.count - 1 //end line
            return TextPosition.position(with: line!.range.location, affinity: behind ? TextAffinity.backward : TextAffinity.forward)
        }
        // detect weather the line is a linebreak token
        if line!.range.length <= 2 {
            let r = line!.range
            let str = (text!.string as NSString).substring(with: r)
            if TextUtilities.textIsLinebreakString(str) {
                // an empty line ("\r", "\n", "\r\n")
                return TextPosition.position(with: line!.range.location)
            }
        }
        // above whole text frame
        if lineIndex == 0 && (isVertical ? (point.x > line!.right) : (point.y < line!.top)) {
            position = 0
            finalAffinity = TextAffinity.forward
            finalAffinityDetected = true
        }
        // below whole text frame
        if lineIndex == lines.count - 1 && (isVertical ? (point.x < line!.left) : (point.y > line!.bottom)) {
            position = line!.range.location + line!.range.length
            finalAffinity = TextAffinity.backward
            finalAffinityDetected = true
        }
        
        // There must be at least one non-linebreak char,
        // ignore the linebreak characters at line end if exists.
        // There must be at least one non-linebreak char,
        // ignore the linebreak characters at line end if exists.
        if position >= line!.range.location + line!.range.length - 1 {
            if position > line!.range.location {
                let c1 = (text!.string as NSString).character(at: position - 1)
                if TextUtilities.textIsLinebreakChar(c1) {
                    position -= 1
                    if position > line!.range.location {
                        let c0 = (text!.string as NSString).character(at: position - 1)
                        if TextUtilities.textIsLinebreakChar(c0) {
                            position -= 1
                        }
                    }
                }
            }
        }
        if position == line!.range.location {
            return TextPosition.position(with: position)
        }
        if position == line!.range.location + line!.range.length {
            return TextPosition.position(with: position, affinity: TextAffinity.backward)
        }
        
        _insideComposedCharacterSequences(line, position: position) { `left`, `right`, prev, next in
            if isVertical {
                position = abs(`left` - point.y) < abs(`right` - point.y) ? prev : next
            } else {
                position = abs(`left` - point.x) < abs(`right` - point.x) ? prev : next
            }
        }
        
        _insideEmoji(line, position: position) { `left`, `right`, prev, next in
            if isVertical {
                position = abs(`left` - point.y) < abs(`right` - point.y) ? prev : next
            } else {
                position = abs(`left` - point.x) < abs(`right` - point.x) ? prev : next
            }
        }
        
        if position < visibleRange.location {
            position = visibleRange.location
        } else if position > visibleRange.location + visibleRange.length {
            position = visibleRange.location + visibleRange.length
        }
        if !finalAffinityDetected {
            let ofs: CGFloat = offset(for: position, lineIndex: lineIndex)
            if ofs != CGFloat.greatestFiniteMagnitude {
                let RTL: Bool = _isRightToLeft(in: line, at: point)
                if position >= line!.range.location + line!.range.length {
                    finalAffinity = RTL ? TextAffinity.forward : TextAffinity.backward
                } else if position <= line!.range.location {
                    finalAffinity = RTL ? TextAffinity.backward : TextAffinity.forward
                } else {
                    finalAffinity = (ofs < (isVertical ? point.y : point.x) && !RTL) ? TextAffinity.forward : TextAffinity.backward
                }
            }
        }
        return TextPosition.position(with: position, affinity: finalAffinity)
    }
    
    /**
     Returns the new position when moving selection grabber in text view.
     
     @discussion There are two grabber in the text selection period, user can only
     move one grabber at the same time.
     
     @param point          A point in the container.
     @param oldPosition    The old text position for the moving grabber.
     @param otherPosition  The other position in text selection view.
     
     @return A text position, or nil if not found.
     */
    @objc(positionForPoint:oldPosition:otherPosition:)
    public func position(for point: CGPoint, oldPosition: TextPosition?, otherPosition: TextPosition?) -> TextPosition? {
        guard let old = oldPosition, let other = otherPosition else {
            return oldPosition
        }
        var point = point
        var newPos = closestPosition(to: point)
        if newPos == nil {
            return oldPosition
        }
        if newPos?.compare(otherPosition) == old.compare(otherPosition) && newPos?.offset != other.offset {
            return newPos
        }
        let lineIndex: Int = self.lineIndex(for: otherPosition)
        if lineIndex == NSNotFound {
            return oldPosition
        }
        let line = lines[lineIndex]
        let vertical = lineRowsEdge[line.row]
        
        if container.isVerticalForm {
            point.x = (vertical.head + vertical.foot) * 0.5
        } else {
            point.y = (vertical.head + vertical.foot) * 0.5
        }
        newPos = closestPosition(to: point)
        if newPos?.compare(otherPosition) == old.compare(otherPosition) && newPos?.offset != other.offset {
            return newPos
        }
        
        if container.isVerticalForm {
            if old.compare(other) == .orderedAscending {
                // search backward
                let range: TextRange? = textRange(byExtending: otherPosition, in: UITextLayoutDirection.up, offset: 1)
                if range != nil {
                    return range?.start
                }
            } else {
                // search forward
                let range: TextRange? = textRange(byExtending: otherPosition, in: UITextLayoutDirection.down, offset: 1)
                if range != nil {
                    return range?.end
                }
            }
        } else {
            if old.compare(other) == .orderedAscending {
                // search backward
                let range: TextRange? = textRange(byExtending: otherPosition, in: UITextLayoutDirection.left, offset: 1)
                if range != nil {
                    return range?.start
                }
            } else {
                // search forward
                let range: TextRange? = textRange(byExtending: otherPosition, in: UITextLayoutDirection.right, offset: 1)
                if range != nil {
                    return range?.end
                }
            }
        }
        return oldPosition
    }
    
    
    /**
     Returns the character or range of characters that is at a given point in the container.
     If there is no text at the point, returns nil.
     
     @discussion This method takes into account the restrict of emoji, line break
     character, binding text and text affinity.
     
     @param point  A point in the container.
     @return An object representing a range that encloses a character (or characters)
     at point. Or nil if not found.
     */
    @objc(textRangeAtPoint:)
    public func textRange(at point: CGPoint) -> TextRange? {
        let lineIndex: Int = self.lineIndex(for: point)
        if lineIndex == NSNotFound {
            return nil
        }
        let textPosition: Int = self.textPosition(for: point, lineIndex: lineIndex)
        if textPosition == NSNotFound {
            return nil
        }
        let pos = self.closestPosition(to: point)
        if pos == nil {
            return nil
        }
        // get write direction
        let RTL: Bool = _isRightToLeft(in: lines[lineIndex], at: point)
        let rect = caretRect(for: pos!)
        
        if rect.isNull {
            return nil
        }
        if container.isVerticalForm {
            let range: TextRange? = textRange(byExtending: pos, in: ((rect.origin.y ) >= point.y && !RTL) ? .up : .down, offset: 1)
            return range
        } else {
            let range: TextRange? = textRange(byExtending: pos, in: ((rect.origin.x ) >= point.x && !RTL) ? .left : .right, offset: 1)
            return range
        }
    }
    
    /**
     Returns the closest character or range of characters that is at a given point in
     the container.
     
     @discussion This method takes into account the restrict of emoji, line break
     character, binding text and text affinity.
     
     @param point  A point in the container.
     @return An object representing a range that encloses a character (or characters)
     at point. Or nil if not found.
     */
    @objc(closestTextRangeAtPoint:)
    public func closestTextRange(at point: CGPoint) -> TextRange? {
        let pos = closestPosition(to: point)
        if pos == nil {
            return nil
        }
        let lineIndex: Int = self.lineIndex(for: pos)
        if lineIndex == NSNotFound {
            return nil
        }
        let line = lines[lineIndex]
        let RTL: Bool = _isRightToLeft(in: line, at: point)
        let rect = caretRect(for: pos!)
        
        if rect.isNull {
            return nil
        }
        var direction: UITextLayoutDirection = .right
        if pos!.offset >= line.range.location + line.range.length {
            if !RTL {
                direction = container.isVerticalForm ? .up : .left
            } else {
                direction = container.isVerticalForm ? .down : .right
            }
        } else if pos!.offset <= line.range.location {
            if !RTL {
                direction = container.isVerticalForm ? .down : .right
            } else {
                direction = container.isVerticalForm ? .up : .left
            }
        } else {
            if container.isVerticalForm {
                direction = ((rect.origin.y ) >= point.y && !RTL) ? .up : .down
            } else {
                direction = ((rect.origin.x ) >= point.x && !RTL) ? .left : .right
            }
        }
        let range: TextRange? = textRange(byExtending: pos, in: direction, offset: 1)
        return range
    }
    
    /**
     If the position is inside an emoji, composed character sequences, line break '\\r\\n'
     or custom binding range, then returns the range by extend the position. Otherwise,
     returns a zero length range from the position.
     
     @param position A text-position object that identifies a location in layout.
     
     @return A text-range object that extend the position. Or nil if an error occurs
     */
    @objc(textRangeByExtendingPosition:)
    public func textRange(byExtending position: TextPosition?) -> TextRange? {
        
        let visibleStart: Int = visibleRange.location
        let visibleEnd: Int = visibleRange.location + visibleRange.length
        guard let p = position, p.offset >= visibleStart, p.offset <= visibleEnd else {
            return nil
        }
        
        // head or tail, returns immediately
        if p.offset == visibleStart {
            return TextRange.range(with: NSRange(location: p.offset, length: 0))
        } else if p.offset == visibleEnd {
            return TextRange.range(with: NSRange(location: p.offset, length: 0), affinity: TextAffinity.backward)
        }
        
        // binding range
        var tRange = NSRange(location: 0, length: 0)
        let binding = text!.attribute(NSAttributedString.Key(rawValue: TextAttribute.textBindingAttributeName), at: p.offset, longestEffectiveRange: &tRange, in: visibleRange)
        if binding != nil && tRange.length != 0 && tRange.location < p.offset {
            return TextRange.range(with: tRange)
        }
        // inside emoji or composed character sequences
        let lineIndex: Int = self.lineIndex(for: position)
        
        if lineIndex != NSNotFound {
            var _prev: Int = 0
            var _next: Int = 0
            var emoji = false
            var seq = false
            let line = lines[lineIndex]
            emoji = _insideEmoji(line, position: p.offset, block: { `left`, `right`, prev, next in
                _prev = prev
                _next = next
            })
            if !emoji {
                seq = _insideComposedCharacterSequences(line, position: p.offset, block: { `left`, `right`, prev, next in
                    _prev = prev
                    _next = next
                })
            }
            if emoji || seq {
                return TextRange.range(with: NSRange(location: _prev, length:_next - _prev))
            }
        }
        
        // inside linebreak '\r\n'
        if p.offset > visibleStart && p.offset < visibleEnd {
            
            let c0 = (text!.string as NSString).character(at: p.offset - 1)
            if (c0 == ("\r" as NSString).character(at: 0)) && p.offset < visibleEnd {
                let c1 = (text!.string as NSString).character(at: p.offset)
                if c1 == ("\n" as NSString).character(at: 0) {
                    return TextRange.range(with: TextPosition.position(with: p.offset - 1), end: TextPosition.position(with: p.offset + 1))
                }
            }
            if TextUtilities.textIsLinebreakChar(c0) && p.affinity == TextAffinity.backward {
                let str = (text!.string as NSString).substring(to: p.offset)
                let len: Int = TextUtilities.textLinebreakTailLength(str)
                return TextRange.range(with: TextPosition.position(with: p.offset - len), end: TextPosition.position(with: p.offset))
            }
        }
        
        return TextRange.range(with: NSRange(location: p.offset, length: 0), affinity: p.affinity)
    }
    
    /**
     Returns a text range at a given offset in a specified direction from another
     text position to its farthest extent in a certain direction of layout.
     
     @param position  A text-position object that identifies a location in layout.
     @param direction A constant that indicates a direction of layout (right, left, up, down).
     @param offset    A character offset from position.
     
     @return A text-range object that represents the distance from position to the
     farthest extent in direction. Or nil if an error occurs.
     */
    @objc(textRangeByExtendingPosition:inDirection:offset:)
    public func textRange(byExtending position: TextPosition?, in direction: UITextLayoutDirection, offset: Int) -> TextRange? {
        
        let visibleStart: Int = visibleRange.location
        let visibleEnd: Int = visibleRange.location + visibleRange.length
        guard let p = position, p.offset >= visibleStart, p.offset <= visibleEnd else {
            return nil
        }
        if offset == 0 {
            return textRange(byExtending: position)
        }
        var offset = offset
        
        let isVerticalForm = container.isVerticalForm
        var verticalMove = false
        var forwardMove = false
        if isVerticalForm {
            verticalMove = direction == .left || direction == .right
            forwardMove = direction == .left || direction == .down
        } else {
            verticalMove = direction == .up || direction == .down
            forwardMove = direction == .down || direction == .right
        }
        if offset < 0 {
            forwardMove = !forwardMove
            offset = -offset
        }
        // head or tail, returns immediately
        if !forwardMove && p.offset == visibleStart {
            return TextRange.range(with: NSRange(location: visibleRange.location, length: 0))
        } else if forwardMove && p.offset == visibleEnd {
            return TextRange.range(with: NSRange(location: p.offset, length: 0), affinity: TextAffinity.backward)
        }

        // extend from position
        guard let fromRange = textRange(byExtending: p) else {
            return nil
        }
        let allForward = TextRange.range(with: fromRange.start, end: TextPosition.position(with: visibleEnd))
        let allBackward = TextRange.range(with: TextPosition.position(with: visibleStart), end: fromRange.end)
        
        if (verticalMove) { // up/down in text layout
            
            let lineIndex: Int = self.lineIndex(for: position)
            if lineIndex == NSNotFound {
                return nil
            }
            let line = lines[lineIndex]
            let moveToRowIndex = line.row + (forwardMove ? offset : -offset)
            if moveToRowIndex < 0 {
                return allBackward
            } else if moveToRowIndex >= Int(rowCount) {
                return allForward
            }
            let ofs: CGFloat = self.offset(for: p.offset, lineIndex: lineIndex)
            if ofs == CGFloat.greatestFiniteMagnitude {
                return nil
            }
            let moveToLineFirstIndex: Int = self.lineIndex(for: moveToRowIndex)
            let moveToLineCount: Int = lineCount(for: moveToRowIndex)
            if moveToLineFirstIndex == NSNotFound || moveToLineCount == NSNotFound || moveToLineCount == 0 {
                return nil
            }
            var mostLeft: CGFloat = CGFloat.greatestFiniteMagnitude
            var mostRight: CGFloat = -CGFloat.greatestFiniteMagnitude
            var mostLeftLine = TextLine()
            var mostRightLine = TextLine()
            var insideIndex: Int = NSNotFound
            
            for i in 0..<moveToLineCount {
                let lineIndex: Int = moveToLineFirstIndex + i
                let line = lines[lineIndex]
                if isVerticalForm {
                    if line.top <= ofs && ofs <= line.bottom {
                        insideIndex = line.index
                        break
                    }
                    if line.top < mostLeft {
                        mostLeft = line.top
                        mostLeftLine = line
                    }
                    if line.bottom > mostRight {
                        mostRight = line.bottom
                        mostRightLine = line
                    }
                } else {
                    if line.left <= ofs && ofs <= line.right {
                        insideIndex = line.index
                        break
                    }
                    if line.left < mostLeft {
                        mostLeft = line.left
                        mostLeftLine = line
                    }
                    if line.right > mostRight {
                        mostRight = line.right
                        mostRightLine = line
                    }
                }
            }
            
            var afinityEdge = false
            if insideIndex == NSNotFound {
                if ofs <= mostLeft {
                    insideIndex = mostLeftLine.index
                } else {
                    insideIndex = mostRightLine.index
                }
                afinityEdge = true
            }
            let insideLine = lines[insideIndex]
            var pos: Int = 0
            if isVerticalForm {
                pos = textPosition(for: CGPoint(x: insideLine.position.x, y: ofs), lineIndex: insideIndex)
            } else {
                pos = textPosition(for: CGPoint(x: ofs, y: insideLine.position.y), lineIndex: insideIndex)
            }
            if pos == NSNotFound {
                return nil
            }
            var extPos: TextPosition?
            
            if afinityEdge {
                if pos == insideLine.range.location + insideLine.range.length {
                    let subStr = (text!.string as NSString).substring(with: insideLine.range)
                    let lineBreakLen: Int = TextUtilities.textLinebreakTailLength(subStr)
                    extPos = TextPosition.position(with: pos - lineBreakLen)
                } else {
                    extPos = TextPosition.position(with: pos)
                }
            } else {
                extPos = TextPosition.position(with: pos)
            }
            
            guard let ext = textRange(byExtending: extPos) else {
                return nil
            }
            if forwardMove {
                return TextRange.range(with: fromRange.start, end: ext.end)
            } else {
                return TextRange.range(with: ext.start, end: fromRange.end)
            }
        } else {
            let toPosition = TextPosition.position(with: p.offset + (forwardMove ? offset : -offset))
            if toPosition.offset <= visibleStart {
                return allBackward
            } else if toPosition.offset >= visibleEnd {
                return allForward
            }
            
            guard let toRange = textRange(byExtending: toPosition) else {
                return nil
            }
            let start: Int = min(fromRange.start.offset, toRange.start.offset)
            let end: Int = max(fromRange.end.offset, toRange.end.offset)
            return TextRange.range(with: NSRange(location: start, length: end - start))
        }
    }

    /**
     Returns the line index for a given text position.
     
     @discussion This method takes into account the text affinity.
     
     @param position A text-position object that identifies a location in layout.
     @return The line index, or NSNotFound if not found.
     */
    @objc(lineIndexForPosition:)
    public func lineIndex(for position: TextPosition?) -> Int {
        guard let p = position else {
            return NSNotFound
        }
        if lines.count == 0 {
            return NSNotFound
        }
        let location = p.offset
        var lo: Int = 0
        var hi: Int = lines.count - 1
        var mid: Int = 0
        if position?.affinity == TextAffinity.backward {
            while lo <= hi {
                mid = (lo + hi) / 2
                let line = lines[mid]
                let range = line.range
                if (range.location < location) && (location <= (range.location + range.length)) {
                    return mid
                }
                if location <= range.location {
                    hi = mid - 1
                } else {
                    lo = mid + 1
                }
            }
        } else {
            while lo <= hi {
                mid = (lo + hi) / 2
                let line = lines[mid]
                let range = line.range
                if (range.location <= location) && (location < (range.location + range.length)) {
                    return mid
                }
                if location < range.location {
                    hi = mid - 1
                } else {
                    lo = mid + 1
                }
            }
        }
        return NSNotFound
    }
    
    /**
     Returns the baseline position for a given text position.
     
     @param position An object that identifies a location in the layout.
     @return The baseline position for text, or CGPointZero if not found.
     */
    @objc(linePositionForPosition:)
    public func linePosition(for position: TextPosition?) -> CGPoint {
        let lineIndex = self.lineIndex(for: position)
        if lineIndex == NSNotFound {
            return CGPoint.zero
        }
        let line = lines[lineIndex]
        let offset = self.offset(for: position!.offset, lineIndex: lineIndex)
        if offset == CGFloat.greatestFiniteMagnitude {
            return CGPoint.zero
        }
        if container.isVerticalForm {
            return CGPoint(x: line.position.x, y: offset)
        } else {
            return CGPoint(x: offset, y: line.position.y)
        }
    }
    
    /**
     Returns a rectangle used to draw the caret at a given insertion point.
     
     @param position An object that identifies a location in the layout.
     @return A rectangle that defines the area for drawing the caret. The width is
     always zero in normal container, the height is always zero in vertical form container.
     If not found, it returns CGRectNull.
     */
    @objc(caretRectForPosition:)
    public func caretRect(for position: TextPosition) -> CGRect {
        let lineIndex = self.lineIndex(for: position)
        if lineIndex == NSNotFound {
            return CGRect.null
        }
        let line = lines[lineIndex]
        let offset = self.offset(for: position.offset, lineIndex: lineIndex)
        if offset == CGFloat.greatestFiniteMagnitude {
            return CGRect.null
        }
        if container.isVerticalForm {
            return CGRect(x: line.bounds.origin.x, y: offset, width: line.bounds.size.width, height: 0)
        } else {
            return CGRect(x: offset, y: line.bounds.origin.y, width: 0, height: line.bounds.size.height)
        }
    }
    
    /**
     Returns the first rectangle that encloses a range of text in the layout.
     
     @param range An object that represents a range of text in layout.
     
     @return The first rectangle in a range of text. You might use this rectangle to
     draw a correction rectangle. The "first" in the name refers the rectangle
     enclosing the first line when the range encompasses multiple lines of text.
     If not found, it returns CGRectNull.
     */
    @objc(firstRectForRange:)
    public func firstRect(for range: TextRange) -> CGRect {
        var range = range
        range = _correctedRange(withEdge: range)!
        let startLineIndex: Int = self.lineIndex(for: range.start)
        let endLineIndex: Int = self.lineIndex(for: range.end)
        if startLineIndex == NSNotFound || endLineIndex == NSNotFound {
            return CGRect.null
        }
        if startLineIndex > endLineIndex {
            return CGRect.null
        }
        let startLine = self.lines[startLineIndex]
        let endLine = self.lines[endLineIndex]
        var lines_ = [TextLine]()
        for i in startLineIndex...endLineIndex {
            let line = self.lines[i]
            if line.row != startLine.row {
                break
            }
            lines_.append(line)
        }
        if container.isVerticalForm {
            if lines_.count == 1 {
                var top: CGFloat = self.offset(for: range.start.offset, lineIndex: startLineIndex)
                var bottom: CGFloat = 0
                if startLine == endLine {
                    bottom = self.offset(for: range.end.offset, lineIndex: startLineIndex)
                } else {
                    bottom = startLine.bottom
                }
                if top == CGFloat.greatestFiniteMagnitude || bottom == CGFloat.greatestFiniteMagnitude {
                    return CGRect.null
                }
                if top > bottom {
                    (top, bottom) = (bottom, top)
                }
                return CGRect(x: startLine.left, y: top, width: startLine.width, height: bottom - top)
            } else {
                var top: CGFloat = self.offset(for: range.start.offset, lineIndex: startLineIndex)
                var bottom: CGFloat = startLine.bottom
                if top == CGFloat.greatestFiniteMagnitude || bottom == CGFloat.greatestFiniteMagnitude {
                    return CGRect.null
                }
                if top > bottom {
                    (top, bottom) = (bottom, top)
                }
                var rect = CGRect(x: startLine.left, y: top, width: startLine.width, height: bottom - top)
                for i in 1..<lines_.count {
                    let line = lines_[i]
                    rect = rect.union(line.bounds)
                }
                return rect
            }
        } else {
            if lines_.count == 1 {
                var `left`: CGFloat = offset(for: range.start.offset, lineIndex: startLineIndex)
                var `right`: CGFloat = 0
                if startLine == endLine {
                    `right` = offset(for: range.end.offset, lineIndex: startLineIndex)
                } else {
                    `right` = startLine.right
                }
                if `left` == CGFloat.greatestFiniteMagnitude || `right` == CGFloat.greatestFiniteMagnitude {
                    return CGRect.null
                }
                if `left` > `right` {
                    (`left`, `right`) = (`right`, `left`)
                }
                return CGRect(x: `left`, y: startLine.top, width: `right` - `left`, height: startLine.height)
            } else {
                var `left`: CGFloat = offset(for: range.start.offset, lineIndex: startLineIndex)
                var `right`: CGFloat = startLine.right
                if `left` == CGFloat.greatestFiniteMagnitude || `right` == CGFloat.greatestFiniteMagnitude {
                    return CGRect.null
                }
                if `left` > `right` {
                    (`left`, `right`) = (`right`, `left`)
                }
                var rect = CGRect(x: `left`, y: startLine.top, width: `right` - `left`, height: startLine.height)
                for i in 1..<lines_.count {
                    let line = lines_[i]
                    rect = rect.union(line.bounds)
                }
                return rect
            }
        }
    }
    
    /**
     Returns the rectangle union that encloses a range of text in the layout.
     
     @param range An object that represents a range of text in layout.
     
     @return A rectangle that defines the area than encloses the range.
     If not found, it returns CGRectNull.
     */
    @objc(rectForRange:)
    public func rect(for range: TextRange?) -> CGRect {
        var rects: [UITextSelectionRect]? = nil
        if let aRange = range {
            rects = selectionRects(for: aRange)
        }
        guard let r = rects, r.count > 0 else {
            return CGRect.null
        }
        var rectUnion = r.first!.rect
        for rect in r {
            rectUnion = rectUnion.union(rect.rect)
        }
        return rectUnion
    }
    
    /**
     Returns an array of selection rects corresponding to the range of text.
     The start and end rect can be used to show grabber.
     
     @param range An object representing a range in text.
     @return An array of `TextSelectionRect` objects that encompass the selection.
     If not found, the array is empty.
     */
    private func _bidiSelectionRects(in line: TextLine, selectionRange: NSRange, isVertical: Bool) -> [TextSelectionRect]? {
        guard let ctLine = line.ctLine, selectionRange.length > 0 else { return nil }
        let runs = CTLineGetGlyphRuns(ctLine)
        let runCount = CFArrayGetCount(runs)
        guard runCount > 1 else { return nil }

        var hasLTR = false
        var hasRTL = false
        for r in 0..<runCount {
            let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
            let isRTL = (CTRunGetStatus(run).rawValue & CTRunStatus.rightToLeft.rawValue) != 0
            if isRTL { hasRTL = true } else { hasLTR = true }
            if hasLTR && hasRTL { break }
        }
        guard hasLTR && hasRTL else { return nil }

        struct Segment {
            var start: CGFloat
            var end: CGFloat
            var isRTL: Bool
        }
        var segments: [Segment] = []
        let selEnd = selectionRange.location + selectionRange.length

        let ctOffset = line.ctStringOffset
        for r in 0..<runCount {
            let run = unsafeBitCast(CFArrayGetValueAtIndex(runs, r), to: CTRun.self)
            let localRunCF = CTRunGetStringRange(run)
            let runCF = CFRange(location: localRunCF.location + ctOffset, length: localRunCF.length)
            let interStart = max(selectionRange.location, runCF.location)
            let interEnd = min(selEnd, runCF.location + runCF.length)
            guard interStart < interEnd else { continue }

            let isRTL = (CTRunGetStatus(run).rawValue & CTRunStatus.rightToLeft.rawValue) != 0
            var runPos = CGPoint.zero
            CTRunGetPositions(run, CFRangeMake(0, 1), &runPos)
            let runWidth = CGFloat(CTRunGetTypographicBounds(run, CFRangeMake(0, 0), nil, nil, nil))
            let runMin = runPos.x
            let runMax = runPos.x + runWidth

            func offsetInsideRun(for stringIndex: Int) -> CGFloat {
                var secondary: CGFloat = 0
                let primary = CTLineGetOffsetForStringIndex(ctLine, stringIndex - ctOffset, &secondary)
                let primaryInRun = (primary >= runMin - 0.5 && primary <= runMax + 0.5)
                let secondaryInRun = (secondary >= runMin - 0.5 && secondary <= runMax + 0.5)
                let chosen: CGFloat
                if primaryInRun && !secondaryInRun {
                    chosen = primary
                } else if secondaryInRun && !primaryInRun {
                    chosen = secondary
                } else {
                    chosen = min(max(primary, runMin), runMax)
                }
                return isVertical ? (chosen + line.position.y) : (chosen + line.position.x)
            }

            let o0 = offsetInsideRun(for: interStart)
            let o1 = offsetInsideRun(for: interEnd)
            let segStart = min(o0, o1)
            let segEnd = max(o0, o1)
            guard segEnd > segStart else { continue }
            segments.append(Segment(start: segStart, end: segEnd, isRTL: isRTL))
        }
        guard !segments.isEmpty else { return nil }

        segments.sort { $0.start < $1.start }
        var merged: [Segment] = [segments[0]]
        for seg in segments.dropFirst() {
            if let last = merged.last, last.isRTL == seg.isRTL, seg.start <= last.end + 0.5 {
                merged[merged.count - 1].end = max(last.end, seg.end)
            } else {
                merged.append(seg)
            }
        }

        return merged.map { seg in
            let rect = TextSelectionRect()
            rect.rect = isVertical
                ? CGRect(x: line.bounds.origin.x, y: seg.start, width: line.width, height: seg.end - seg.start)
                : CGRect(x: seg.start, y: line.bounds.origin.y, width: seg.end - seg.start, height: line.height)
            rect.isVertical = isVertical
            rect.writingDirection = seg.isRTL ? .rightToLeft : .leftToRight
            return rect
        }
    }

    @objc(selectionRectsForRange:)
    public func selectionRects(for range: TextRange) -> [TextSelectionRect] {
        
        let range = _correctedRange(withEdge: range)!
        let isVertical = container.isVerticalForm
        var rects: [TextSelectionRect] = []
        
        var startLineIndex: Int = lineIndex(for: range.start)
        var endLineIndex: Int = lineIndex(for: range.end)
        if startLineIndex == NSNotFound || endLineIndex == NSNotFound {
            return rects
        }
        if startLineIndex > endLineIndex {
            TextUtilities.numberSwap(&startLineIndex, b: &endLineIndex)
        }
        let startLine = lines[startLineIndex]
        let endLine = lines[endLineIndex]
        var offsetStart: CGFloat = offset(for: range.start.offset, lineIndex: startLineIndex)
        var offsetEnd: CGFloat = offset(for: range.end.offset, lineIndex: endLineIndex)
        let start = TextSelectionRect()
        if isVertical {
            start.rect = CGRect(x: startLine.left, y: offsetStart, width: startLine.width, height: 0)
        } else {
            start.rect = CGRect(x: offsetStart, y: startLine.top, width: 0, height: startLine.height)
        }
        start.containsStart = true
        start.isVertical = isVertical
        rects.append(start)
        let end = TextSelectionRect()
        if isVertical {
            end.rect = CGRect(x: endLine.left, y: offsetEnd, width: endLine.width, height: 0)
        } else {
            end.rect = CGRect(x: offsetEnd, y: endLine.top, width: 0, height: endLine.height)
        }
        end.containsEnd = true
        end.isVertical = isVertical
        rects.append(end)
        
        if startLine.row == endLine.row {
            // same row
            if startLineIndex == endLineIndex {
                let minOffset = min(range.start.offset, range.end.offset)
                let maxOffset = max(range.start.offset, range.end.offset)
                if let bidiRects = _bidiSelectionRects(
                    in: startLine,
                    selectionRange: NSRange(location: minOffset, length: maxOffset - minOffset),
                    isVertical: isVertical
                ) {
                    rects.append(contentsOf: bidiRects)
                    return rects
                }
            }
            if offsetStart > offsetEnd {
                TextUtilities.numberSwap(&offsetStart, b: &offsetEnd)
            }
            let rect = TextSelectionRect()
            if isVertical {
                rect.rect = CGRect(x: startLine.bounds.origin.x, y: offsetStart, width: max(startLine.width, endLine.width), height: offsetEnd - offsetStart)
            } else {
                rect.rect = CGRect(x: offsetStart, y: startLine.bounds.origin.y, width: offsetEnd - offsetStart, height: max(startLine.height, endLine.height))
            }
            rect.isVertical = isVertical
            rects.append(rect)
        } else { // more than one row
            
            // start line select rect
            let topRect = TextSelectionRect()
            topRect.isVertical = isVertical
            let topOffset: CGFloat = offset(for: range.start.offset, lineIndex: startLineIndex)
            let topRun = _run(for: startLine, position: range.start)
            if topRun != nil && (CTRunGetStatus(topRun!).rawValue & CTRunStatus.rightToLeft.rawValue) != 0 {
                if isVertical {
                    topRect.rect = CGRect(x: startLine.left, y: (container.path != nil) ? startLine.top : container.insets.top, width: startLine.width, height: topOffset - startLine.top)
                } else {
                    topRect.rect = CGRect(x: (container.path != nil) ? startLine.left : container.insets.left, y: startLine.top, width: topOffset - startLine.left, height: startLine.height)
                }
                topRect.writingDirection = NSWritingDirection.rightToLeft
            } else {
                if isVertical {
                    topRect.rect = CGRect(x: startLine.left, y: topOffset, width: startLine.width, height: ((container.path != nil) ? startLine.bottom : container.size.height - container.insets.bottom) - topOffset)
                } else {
                    topRect.rect = CGRect(x: topOffset, y: startLine.top, width: ((container.path != nil) ? startLine.right : container.size.width - container.insets.right) - topOffset, height: startLine.height)
                }
            }
            rects.append(topRect)
            // end line select rect
            let bottomRect = TextSelectionRect()
            bottomRect.isVertical = isVertical
            let bottomOffset: CGFloat = offset(for: range.end.offset, lineIndex: endLineIndex)
            let bottomRun = _run(for: endLine, position: range.end)
            
            if (bottomRun != nil) && (CTRunGetStatus(bottomRun!).rawValue & CTRunStatus.rightToLeft.rawValue) != 0 {
                if isVertical {
                    bottomRect.rect = CGRect(x: endLine.left, y: bottomOffset, width: endLine.width, height: ((container.path != nil) ? endLine.bottom : container.size.height - container.insets.bottom) - bottomOffset)
                } else {
                    bottomRect.rect = CGRect(x: bottomOffset, y: endLine.top, width: ((container.path != nil) ? endLine.right : container.size.width - container.insets.right) - bottomOffset, height: endLine.height)
                }
                bottomRect.writingDirection = .rightToLeft
            } else {
                if isVertical {
                    let top: CGFloat = (container.path != nil) ? endLine.top : container.insets.top
                    bottomRect.rect = CGRect(x: endLine.left, y: top, width: endLine.width, height: bottomOffset - top)
                } else {
                    let `left`: CGFloat = (container.path != nil) ? endLine.left : container.insets.left
                    bottomRect.rect = CGRect(x: `left`, y: endLine.top, width: bottomOffset - `left`, height: endLine.height)
                }
            }
            rects.append(bottomRect)
            
            if endLineIndex - startLineIndex >= 2 {
                var r = CGRect.zero
                var startLineDetected = false
                for l in startLineIndex + 1..<endLineIndex {
                    let line = lines[l]
                    if line.row == startLine.row || line.row == endLine.row {
                        continue
                    }
                    if !startLineDetected {
                        r = line.bounds
                        startLineDetected = true
                    } else {
                        r = r.union(line.bounds)
                    }
                }
                if startLineDetected {
                    if isVertical {
                        if container.path == nil {
                            r.origin.y = container.insets.top
                            r.size.height = container.size.height - container.insets.bottom - container.insets.top
                        }
                        r.size.width = topRect.rect.minX - bottomRect.rect.maxX
                        r.origin.x = bottomRect.rect.maxX
                    } else {
                        if container.path == nil {
                            r.origin.x = container.insets.left
                            r.size.width = container.size.width - container.insets.right - container.insets.left
                        }
                        r.origin.y = topRect.rect.maxY
                        r.size.height = bottomRect.rect.origin.y - r.origin.y
                    }
                    let rect = TextSelectionRect()
                    rect.rect = r
                    rect.isVertical = isVertical
                    rects.append(rect)
                }
            } else {
                if isVertical {
                    var r0: CGRect = bottomRect.rect
                    var r1: CGRect = topRect.rect
                    let mid: CGFloat = (r0.maxX + r1.minX) * 0.5
                    r0.size.width = mid - r0.origin.x
                    let r1ofs: CGFloat = r1.origin.x - mid
                    r1.origin.x -= r1ofs
                    r1.size.width += r1ofs
                    topRect.rect = r1
                    bottomRect.rect = r0
                } else {
                    var r0: CGRect = topRect.rect
                    var r1: CGRect = bottomRect.rect
                    let mid: CGFloat = (r0.maxY + r1.minY) * 0.5
                    r0.size.height = mid - r0.origin.y
                    let r1ofs: CGFloat = r1.origin.y - mid
                    r1.origin.y -= r1ofs
                    r1.size.height += r1ofs
                    topRect.rect = r0
                    bottomRect.rect = r1
                }
            }
        }
        
        return rects
    }
    
    /**
     Returns an array of selection rects corresponding to the range of text.
     
     @param range An object representing a range in text.
     @return An array of `TextSelectionRect` objects that encompass the selection.
     If not found, the array is empty.
     */
    @objc(selectionRectsWithoutStartAndEndForRange:)
    public func selectionRectsWithoutStartAndEnd(for range: TextRange) -> [TextSelectionRect] {
        
        var rects = selectionRects(for: range)
        var i = 0, max = rects.count
        while i < max {
            let rect = rects[i]
            if rect.containsStart || rect.containsEnd {
                rects.remove(at: i)
                i -= 1
                max -= 1
            }
            i += 1
        }
        return rects
    }
    
    /**
     Returns the start and end selection rects corresponding to the range of text.
     The start and end rect can be used to show grabber.
     
     @param range An object representing a range in text.
     @return An array of `TextSelectionRect` objects contains the start and end to
     the selection. If not found, the array is empty.
     */
    @objc(selectionRectsWithOnlyStartAndEndForRange:)
    public func selectionRectsWithOnlyStartAndEnd(for range: TextRange) -> [TextSelectionRect] {
        
        var rects = selectionRects(for: range)
        var i = 0, max = rects.count
        while i < max {
            let rect = rects[i]
            if rect.containsStart && rect.containsEnd {
                rects.remove(at: i)
                i -= 1
                max -= 1
            }
            i += 1
        }
        return rects
    }
    
}
